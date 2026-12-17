import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { db } from './db.js';
import { firebaseFirestore } from './firebase-admin.js';

type MirrorCollection =
  | 'serviceCategories'
  | 'services'
  | 'serviceAreas'
  | 'customers'
  | 'technicians'
  | 'bookings'
  | 'jobs'
  | 'payments'
  | 'refunds'
  | 'payouts'
  | 'complaints'
  | 'auditLogs';

export type FirebaseSyncSummary = Record<MirrorCollection, number> & {
  total: number;
  syncedAt: string;
};

function money(value: unknown) {
  if (value === null || value === undefined) return null;
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : null;
}

function timestamp(value: Date | null | undefined) {
  return value ? Timestamp.fromDate(value) : null;
}

/**
 * Mirrors operational, admin-visible data into Firestore. PostgreSQL remains
 * the source of truth. Secrets, password hashes, session tokens, Aadhaar
 * fingerprints and private storage object keys are deliberately excluded.
 */
export async function syncBusinessToFirebase(
  businessId: string,
  actorId?: string,
): Promise<FirebaseSyncSummary> {
  const firestore = firebaseFirestore();
  if (!firestore) {
    throw new Error('Firebase sync is not configured');
  }

  const [
    business,
    categories,
    services,
    areas,
    customers,
    technicians,
    bookings,
    jobs,
    payments,
    refunds,
    payouts,
    complaints,
    auditLogs,
  ] = await Promise.all([
    db.business.findUnique({
      where: { id: businessId },
      select: { id: true, name: true, slug: true, commissionRate: true, updatedAt: true },
    }),
    db.serviceCategory.findMany({
      where: { businessId, deletedAt: null },
      orderBy: [{ displayOrder: 'asc' }, { name: 'asc' }],
    }),
    db.service.findMany({
      where: { businessId, deletedAt: null },
      include: {
        category: { select: { name: true } },
        coverage: { include: { serviceArea: { select: { id: true, name: true, postalCodes: true } } } },
      },
      orderBy: { name: 'asc' },
    }),
    db.serviceArea.findMany({ where: { businessId }, orderBy: { name: 'asc' } }),
    db.customer.findMany({
      where: { businessId },
      include: {
        user: { select: { id: true, name: true, email: true, phone: true, status: true, createdAt: true, updatedAt: true } },
        addresses: { select: { id: true, label: true, line1: true, line2: true, city: true, state: true, postalCode: true } },
        _count: { select: { bookings: true, supportTickets: true } },
      },
    }),
    db.technician.findMany({
      where: { businessId },
      include: {
        user: { select: { id: true, name: true, email: true, phone: true, status: true, createdAt: true, updatedAt: true } },
        documents: { select: { id: true, type: true, status: true, rejectionReason: true, uploadedAt: true, reviewedAt: true, reviewedById: true } },
        serviceAreas: { include: { serviceArea: { select: { id: true, name: true, postalCodes: true } } } },
      },
    }),
    db.booking.findMany({
      where: { businessId, deletedAt: null },
      include: {
        customer: { include: { user: { select: { name: true, email: true, phone: true } } } },
        service: { select: { id: true, name: true, durationMinutes: true, pricingType: true } },
        address: { select: { id: true, label: true, line1: true, line2: true, city: true, state: true, postalCode: true } },
      },
      orderBy: { createdAt: 'desc' },
    }),
    db.job.findMany({
      where: { booking: { businessId, deletedAt: null } },
      include: {
        booking: { select: { id: true, scheduledAt: true, status: true, serviceId: true, customerId: true } },
        assignments: {
          where: { unassignedAt: null },
          include: { technician: { include: { user: { select: { name: true } } } } },
        },
        photos: {
          select: { id: true, type: true, objectKey: true, mimeType: true, size: true, createdAt: true },
        },
      },
      orderBy: { createdAt: 'desc' },
    }),
    db.payment.findMany({
      where: { invoice: { businessId } },
      include: { invoice: { select: { id: true, number: true, bookingId: true } } },
      orderBy: { createdAt: 'desc' },
    }),
    db.refund.findMany({
      where: { payment: { invoice: { businessId } } },
      orderBy: { createdAt: 'desc' },
    }),
    db.payoutRequest.findMany({
      where: { businessId },
      include: { technician: { include: { user: { select: { name: true } } } } },
      orderBy: { requestedAt: 'desc' },
    }),
    db.supportTicket.findMany({
      where: { businessId },
      orderBy: { createdAt: 'desc' },
    }),
    db.auditLog.findMany({
      where: { businessId },
      take: 500,
      orderBy: { createdAt: 'desc' },
    }),
  ]);

  if (!business) throw new Error('Business not found');

  const root = firestore.collection('businesses').doc(businessId);
  const writer = firestore.bulkWriter();
  const put = (collection: MirrorCollection, id: string, data: Record<string, unknown>) => {
    writer.set(root.collection(collection).doc(id), { ...data, firebaseSyncedAt: FieldValue.serverTimestamp() });
  };

  writer.set(root, {
    name: business.name,
    slug: business.slug,
    commissionRate: money(business.commissionRate),
    source: 'fieldops-api',
    lastFullSyncAt: FieldValue.serverTimestamp(),
    lastSyncActorId: actorId ?? null,
    updatedAt: timestamp(business.updatedAt),
  }, { merge: true });

  for (const row of categories) put('serviceCategories', row.id, {
    name: row.name, description: row.description, displayOrder: row.displayOrder,
    active: row.active, createdAt: timestamp(row.createdAt), updatedAt: timestamp(row.updatedAt),
  });
  for (const row of services) put('services', row.id, {
    categoryId: row.categoryId, categoryName: row.category.name, name: row.name,
    description: row.description, pricingType: row.pricingType,
    basePrice: money(row.basePrice), maxPrice: money(row.maxPrice), taxRate: money(row.taxRate),
    durationMinutes: row.durationMinutes, requiredSkills: row.requiredSkills, active: row.active,
    serviceAreas: row.coverage.filter((x) => x.active).map((x) => x.serviceArea),
    createdAt: timestamp(row.createdAt), updatedAt: timestamp(row.updatedAt),
  });
  for (const row of areas) put('serviceAreas', row.id, {
    name: row.name, postalCodes: row.postalCodes, active: row.active,
  });
  for (const row of customers) put('customers', row.id, {
    userId: row.userId, name: row.user.name, email: row.user.email, phone: row.user.phone,
    status: row.user.status, notes: row.notes, addresses: row.addresses,
    bookingCount: row._count.bookings, supportTicketCount: row._count.supportTickets,
    createdAt: timestamp(row.user.createdAt), updatedAt: timestamp(row.user.updatedAt),
  });
  for (const row of technicians) put('technicians', row.id, {
    userId: row.userId, name: row.user.name, email: row.user.email, phone: row.user.phone,
    status: row.user.status, skills: row.skills, experienceYears: row.experienceYears,
    city: row.city, state: row.state, postalCode: row.postalCode, rating: money(row.rating),
    available: row.available, verificationStatus: row.verificationStatus,
    profileCompletedAt: timestamp(row.profileCompletedAt),
    documents: row.documents.map((document) => ({ ...document, uploadedAt: timestamp(document.uploadedAt), reviewedAt: timestamp(document.reviewedAt) })),
    serviceAreas: row.serviceAreas.filter((x) => x.active).map((x) => x.serviceArea),
    createdAt: timestamp(row.user.createdAt), updatedAt: timestamp(row.user.updatedAt),
  });
  for (const row of bookings) put('bookings', row.id, {
    customerId: row.customerId, customer: row.customer.user, serviceId: row.serviceId,
    service: row.service, address: row.address, status: row.status,
    scheduledAt: timestamp(row.scheduledAt), instructions: row.instructions,
    estimatedPrice: money(row.estimatedPrice), finalPrice: money(row.finalPrice),
    cancelledReason: row.cancelledReason, createdAt: timestamp(row.createdAt), updatedAt: timestamp(row.updatedAt),
  });
  for (const row of jobs) put('jobs', row.id, {
    bookingId: row.bookingId, booking: { ...row.booking, scheduledAt: timestamp(row.booking.scheduledAt) },
    status: row.status, priority: row.priority, startedAt: timestamp(row.startedAt),
    completedAt: timestamp(row.completedAt),
    technician: row.assignments[0] ? { id: row.assignments[0].technicianId, name: row.assignments[0].technician.user.name } : null,
    photos: row.photos.map((photo) => ({ ...photo, createdAt: timestamp(photo.createdAt) })),
    createdAt: timestamp(row.createdAt), updatedAt: timestamp(row.updatedAt),
  });
  for (const row of payments) put('payments', row.id, {
    invoice: row.invoice, provider: row.provider, method: row.method, currency: row.currency,
    amount: money(row.amount), status: row.status, failureReason: row.failureReason,
    verifiedAt: timestamp(row.verifiedAt), createdAt: timestamp(row.createdAt), updatedAt: timestamp(row.updatedAt),
  });
  for (const row of refunds) put('refunds', row.id, {
    paymentId: row.paymentId, amount: money(row.amount), status: row.status, reason: row.reason,
    failureReason: row.failureReason, reviewedById: row.reviewedById,
    createdAt: timestamp(row.createdAt), updatedAt: timestamp(row.updatedAt), processedAt: timestamp(row.processedAt),
  });
  for (const row of payouts) put('payouts', row.id, {
    technicianId: row.technicianId, technicianName: row.technician.user.name,
    amount: money(row.amount), status: row.status, reference: row.reference,
    failureReason: row.failureReason, requestedById: row.requestedById, approvedById: row.approvedById,
    requestedAt: timestamp(row.requestedAt), approvedAt: timestamp(row.approvedAt),
    processedAt: timestamp(row.processedAt), updatedAt: timestamp(row.updatedAt),
  });
  for (const row of complaints) put('complaints', row.id, {
    customerId: row.customerId, bookingId: row.bookingId, jobId: row.jobId,
    technicianId: row.technicianId, subject: row.subject, description: row.description,
    status: row.status, priority: row.priority, assignedToId: row.assignedToId,
    adminNotes: row.adminNotes, resolution: row.resolution, resolvedAt: timestamp(row.resolvedAt),
    reopenedAt: timestamp(row.reopenedAt), createdAt: timestamp(row.createdAt), updatedAt: timestamp(row.updatedAt),
  });
  for (const row of auditLogs) put('auditLogs', row.id, {
    actorId: row.actorId, action: row.action, entity: row.entity, entityId: row.entityId,
    metadata: row.metadata, createdAt: timestamp(row.createdAt),
  });

  await writer.close();
  const counts = {
    serviceCategories: categories.length, services: services.length, serviceAreas: areas.length,
    customers: customers.length, technicians: technicians.length, bookings: bookings.length,
    jobs: jobs.length, payments: payments.length, refunds: refunds.length, payouts: payouts.length,
    complaints: complaints.length, auditLogs: auditLogs.length,
  };
  return {
    ...counts,
    total: Object.values(counts).reduce((sum, count) => sum + count, 0),
    syncedAt: new Date().toISOString(),
  };
}

const scheduled = new Map<string, NodeJS.Timeout>();

/** Coalesces bursts of Admin edits into one full business mirror refresh. */
export function scheduleBusinessFirebaseSync(businessId: string, actorId?: string) {
  if (!firebaseFirestore()) return;
  const previous = scheduled.get(businessId);
  if (previous) clearTimeout(previous);
  scheduled.set(businessId, setTimeout(() => {
    scheduled.delete(businessId);
    void syncBusinessToFirebase(businessId, actorId).catch((error) => {
      const detail = error instanceof Error ? error.message : String(error);
      console.warn(`[firebase-sync] Background sync failed for ${businessId}: ${detail}`);
    });
  }, 300));
}
