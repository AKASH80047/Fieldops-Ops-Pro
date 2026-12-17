import crypto from 'node:crypto';

import { Router } from 'express';
import { z } from 'zod';

import { db } from './db.js';
import { AppError } from './errors.js';
import { scheduleBusinessFirebaseSync } from './firebase-sync.js';
import { allow } from './middleware.js';
import type { AuthRequest } from './types.js';

export const jobPhotosRouter = Router();

const technicianOnly = allow('TECHNICIAN');
const photoType = z.enum(['BEFORE', 'AFTER']);
const allowedMimeTypes = new Set(['image/jpeg', 'image/png', 'image/webp']);
const maximumPhotoSize = 10 * 1024 * 1024;

function storageConfig() {
  const baseUrl = process.env.OBJECT_STORAGE_SIGNER_URL;
  const token = process.env.OBJECT_STORAGE_SIGNER_TOKEN;
  if (!baseUrl || !token) {
    throw new AppError(503, 'Job photo storage is not configured', 'STORAGE_NOT_CONFIGURED');
  }
  return { baseUrl: baseUrl.replace(/\/$/, ''), token };
}

async function storageCall(action: 'upload' | 'verify', payload: Record<string, unknown>) {
  const storage = storageConfig();
  let response: Response;
  try {
    response = await fetch(`${storage.baseUrl}/${action}`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${storage.token}`,
      },
      body: JSON.stringify(payload),
    });
  } catch {
    throw new AppError(502, 'Job photo storage is unavailable', 'STORAGE_UNAVAILABLE');
  }
  if (!response.ok) {
    throw new AppError(502, 'Job photo storage rejected the request', 'STORAGE_PROVIDER_ERROR');
  }
  return await response.json() as Record<string, unknown>;
}

async function assignedJob(req: AuthRequest) {
  const technician = await db.technician.findFirst({
    where: {
      userId: req.identity!.userId,
      businessId: req.identity!.businessId,
      verificationStatus: 'APPROVED',
    },
  });
  const job = technician && await db.job.findFirst({
    where: {
      id: req.params.id,
      booking: { businessId: req.identity!.businessId },
      assignments: { some: { technicianId: technician.id, unassignedAt: null } },
      status: { in: ['IN_PROGRESS', 'PAUSED'] },
    },
  });
  if (!technician || !job) {
    throw new AppError(403, 'Photos may be added only to an active assigned job', 'JOB_PHOTO_NOT_ALLOWED');
  }
  return job;
}

jobPhotosRouter.post(
  '/technician/jobs/:id/photos/upload-intent',
  technicianOnly,
  async (req: AuthRequest, res) => {
    const input = z.object({
      type: photoType,
      mimeType: z.string().trim().max(100),
      size: z.coerce.number().int().positive().max(maximumPhotoSize),
      fileName: z.string().trim().min(1).max(180),
    }).parse(req.body);
    if (!allowedMimeTypes.has(input.mimeType)) {
      throw new AppError(422, 'Only JPEG, PNG or WebP photos are accepted', 'PHOTO_TYPE_NOT_ALLOWED');
    }
    const job = await assignedJob(req);
    const extension = input.fileName.split('.').pop()?.toLowerCase().replace(/[^a-z0-9]/g, '') || 'jpg';
    const objectKey = `${req.identity!.businessId}/jobs/${job.id}/photos/${input.type}/${crypto.randomUUID()}.${extension}`;
    const provider = await storageCall('upload', {
      objectKey,
      mimeType: input.mimeType,
      size: input.size,
      expiresInSeconds: 900,
    });
    const parsed = z.object({
      url: z.string().url(),
      headers: z.record(z.string(), z.string()).optional(),
      expiresAt: z.string().optional(),
    }).parse(provider);
    res.status(201).json({
      data: {
        uploadUrl: parsed.url,
        headers: parsed.headers ?? {},
        objectKey,
        expiresAt: parsed.expiresAt,
      },
    });
  },
);

jobPhotosRouter.post(
  '/technician/jobs/:id/photos',
  technicianOnly,
  async (req: AuthRequest, res) => {
    const input = z.object({
      type: photoType,
      objectKey: z.string().trim().min(20).max(700),
      mimeType: z.string().trim().max(100),
      size: z.coerce.number().int().positive().max(maximumPhotoSize),
    }).parse(req.body);
    if (!allowedMimeTypes.has(input.mimeType)) {
      throw new AppError(422, 'Photo format is not supported', 'PHOTO_TYPE_NOT_ALLOWED');
    }
    const job = await assignedJob(req);
    const expectedPrefix = `${req.identity!.businessId}/jobs/${job.id}/photos/${input.type}/`;
    if (!input.objectKey.startsWith(expectedPrefix)) {
      throw new AppError(422, 'Photo object does not belong to this job', 'INVALID_PHOTO_OBJECT');
    }
    const verified = await storageCall('verify', {
      objectKey: input.objectKey,
      mimeType: input.mimeType,
      maxSize: maximumPhotoSize,
      malwareScanRequired: true,
    });
    if (verified.exists !== true || verified.safe !== true) {
      throw new AppError(422, 'Photo is missing or has not passed security scanning', 'PHOTO_NOT_VERIFIED');
    }
    const duplicate = await db.jobPhoto.findFirst({
      where: { jobId: job.id, objectKey: input.objectKey },
    });
    if (duplicate) return void res.json({ data: duplicate, duplicate: true });
    const photo = await db.jobPhoto.create({
      data: {
        jobId: job.id,
        type: input.type,
        objectKey: input.objectKey,
        mimeType: input.mimeType,
        size: input.size,
      },
    });
    await db.auditLog.create({
      data: {
        businessId: req.identity!.businessId,
        actorId: req.identity!.userId,
        action: 'JOB_PHOTO_ADDED',
        entity: 'JobPhoto',
        entityId: photo.id,
        metadata: { jobId: job.id, type: input.type },
      },
    });
    scheduleBusinessFirebaseSync(req.identity!.businessId, req.identity!.userId);
    res.status(201).json({ data: photo });
  },
);
