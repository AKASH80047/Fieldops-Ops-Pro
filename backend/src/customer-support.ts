import { Router } from 'express';
import { z } from 'zod';

import { db } from './db.js';
import { AppError } from './errors.js';
import { scheduleBusinessFirebaseSync } from './firebase-sync.js';
import { allow } from './middleware.js';
import type { AuthRequest } from './types.js';

export const customerSupportRouter = Router();

customerSupportRouter.get(
  '/customer/support-tickets',
  allow('CUSTOMER'),
  async (req: AuthRequest, res) => {
    const customer = await db.customer.findFirst({
      where: {
        userId: req.identity!.userId,
        businessId: req.identity!.businessId,
      },
    });
    if (!customer) throw new AppError(403, 'Customer profile required');
    const data = await db.supportTicket.findMany({
      where: { businessId: req.identity!.businessId, customerId: customer.id },
      orderBy: { createdAt: 'desc' },
    });
    res.json({ data });
  },
);

customerSupportRouter.post(
  '/customer/support-tickets',
  allow('CUSTOMER'),
  async (req: AuthRequest, res) => {
    const input = z.object({
      subject: z.string().trim().min(3).max(160),
      description: z.string().trim().min(10).max(5000),
      priority: z.enum(['LOW', 'NORMAL', 'HIGH', 'URGENT']).default('NORMAL'),
      bookingId: z.string().uuid().optional(),
    }).parse(req.body);
    const customer = await db.customer.findFirst({
      where: {
        userId: req.identity!.userId,
        businessId: req.identity!.businessId,
      },
    });
    if (!customer) throw new AppError(403, 'Customer profile required');

    if (input.bookingId) {
      const booking = await db.booking.findFirst({
        where: {
          id: input.bookingId,
          customerId: customer.id,
          businessId: req.identity!.businessId,
          deletedAt: null,
        },
      });
      if (!booking) throw new AppError(422, 'Booking does not belong to this customer');
    }

    const data = await db.$transaction(async (tx) => {
      const ticket = await tx.supportTicket.create({
        data: {
          businessId: req.identity!.businessId,
          customerId: customer.id,
          bookingId: input.bookingId,
          subject: input.subject,
          description: input.description,
          priority: input.priority,
          status: 'OPEN',
        },
      });
      await tx.auditLog.create({
        data: {
          businessId: req.identity!.businessId,
          actorId: req.identity!.userId,
          action: 'CUSTOMER_COMPLAINT_REGISTERED',
          entity: 'SupportTicket',
          entityId: ticket.id,
          metadata: { priority: input.priority, bookingId: input.bookingId },
        },
      });
      return ticket;
    });
    scheduleBusinessFirebaseSync(req.identity!.businessId, req.identity!.userId);
    res.status(201).json({ data });
  },
);
