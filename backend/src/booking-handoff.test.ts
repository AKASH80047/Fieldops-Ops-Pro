import { beforeEach, describe, expect, it, vi } from 'vitest';
import request from 'supertest';

const mocks = vi.hoisted(() => ({
  serviceFindMany: vi.fn(),
  serviceCount: vi.fn(),
  serviceFindFirst: vi.fn(),
  categoryFindMany: vi.fn(),
  categoryFindFirst: vi.fn(),
  categoryCount: vi.fn(),
  serviceAreaCount: vi.fn(),
  customerFindFirst: vi.fn(),
  addressFindMany: vi.fn(),
  addressCreate: vi.fn(),
  addressFindFirst: vi.fn(),
  addressUpdate: vi.fn(),
  addressDelete: vi.fn(),
  bookingFindMany: vi.fn(),
  bookingFindFirst: vi.fn(),
  technicianFindFirst: vi.fn(),
  jobFindMany: vi.fn(),
  jobCount: vi.fn(),
  customerCount: vi.fn(),
  technicianCount: vi.fn(),
  bookingCount: vi.fn(),
  paymentFindMany: vi.fn(),
  paymentAggregate: vi.fn(),
  payoutRequestCount: vi.fn(),
  supportTicketCount: vi.fn(),
  transaction: vi.fn(),
  tx: {
    service: { create: vi.fn(), update: vi.fn() },
    booking: { create: vi.fn(), update: vi.fn() },
    auditLog: { create: vi.fn() },
    technician: { findFirst: vi.fn(), findMany: vi.fn() },
    notification: { createMany: vi.fn() },
    job: { findFirst: vi.fn(), update: vi.fn() },
    jobAssignment: { findMany: vi.fn(), create: vi.fn() },
    jobStatusHistory: { create: vi.fn() },
    $queryRaw: vi.fn(),
  },
}));

vi.mock('./db.js', () => ({
  db: {
    service: {
      findMany: mocks.serviceFindMany,
      count: mocks.serviceCount,
      findFirst: mocks.serviceFindFirst,
    },
    serviceCategory: {
      findMany: mocks.categoryFindMany,
      findFirst: mocks.categoryFindFirst,
      count: mocks.categoryCount,
    },
    serviceArea: {
      count: mocks.serviceAreaCount,
    },
    customer: {
      findFirst: mocks.customerFindFirst,
      count: mocks.customerCount,
    },
    address: {
      findMany: mocks.addressFindMany,
      create: mocks.addressCreate,
      findFirst: mocks.addressFindFirst,
      update: mocks.addressUpdate,
      delete: mocks.addressDelete,
    },
    booking: {
      findMany: mocks.bookingFindMany,
      findFirst: mocks.bookingFindFirst,
      count: mocks.bookingCount,
    },
    technician: {
      findFirst: mocks.technicianFindFirst,
      count: mocks.technicianCount,
    },
    job: {
      findMany: mocks.jobFindMany,
      count: mocks.jobCount,
    },
    payment: {
      findMany: mocks.paymentFindMany,
      aggregate: mocks.paymentAggregate,
    },
    payoutRequest: { count: mocks.payoutRequestCount },
    supportTicket: { count: mocks.supportTicketCount },
    $transaction: mocks.transaction,
  },
}));

import { app } from './app.js';
import { signAccess } from './security.js';

const businessId = 'f07de076-8e61-4268-bf0b-d2b0856c738c';
const customerId = '657b8f3e-dd36-47f1-a67b-9ff27c664fbe';
const serviceId = '98746e1c-5d8d-468b-b006-f976e0e8e615';
const categoryId = '28746e1c-5d8d-468b-b006-f976e0e8e611';
const addressId = 'f8459659-6f30-436f-8982-a5489069feb1';
const serviceAreaId = '73ffb4a2-534c-4c31-bd05-698f5a207b44';
const jobId = 'a66bdce2-6cd8-4105-8611-ad3d38df927d';
const technicianId = 'dc02eb4a-bd63-4cf6-8478-e63ef13a6c73';

const customerToken = signAccess({
  userId: 'customer-user-1',
  businessId,
  role: 'CUSTOMER',
  permissions: [],
});
const technicianToken = signAccess({
  userId: 'technician-user-1',
  businessId,
  role: 'TECHNICIAN',
  permissions: [],
});
const managerToken = signAccess({
  userId: 'manager-user-1',
  businessId,
  role: 'MANAGER',
  permissions: [],
});

describe('customer booking, idempotency, and technician/manager handoff', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mocks.transaction.mockImplementation(async (operation: unknown) => {
      if (Array.isArray(operation)) return Promise.all(operation);
      return (operation as (tx: typeof mocks.tx) => unknown)(mocks.tx);
    });
  });

  it('paginates services with category filtering and returns service by UUID', async () => {
    const sampleService = {
      id: serviceId,
      categoryId,
      name: 'AC deep service',
      description: 'Foam jet clean',
      basePrice: '799.00',
      taxRate: '18.00',
      durationMinutes: 60,
      category: { id: categoryId, name: 'AC & HVAC' },
      coverage: [
        {
          active: true,
          serviceAreaId,
          serviceArea: { id: serviceAreaId, name: 'Central', active: true, postalCodes: ['560001'] },
        },
      ],
    };
    mocks.serviceFindMany.mockResolvedValue([sampleService]);
    mocks.serviceCount.mockResolvedValue(25);
    mocks.serviceFindFirst.mockResolvedValue(sampleService);

    const listRes = await request(app)
      .get(`/api/v1/services?page=2&limit=10&categoryId=${categoryId}`)
      .set('Authorization', `Bearer ${customerToken}`);

    expect(listRes.status).toBe(200);
    expect(listRes.body.meta).toEqual({ page: 2, limit: 10, total: 25 });
    expect(listRes.body.data).toHaveLength(1);
    expect(mocks.serviceFindMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({ businessId, active: true, deletedAt: null, categoryId }),
        skip: 10,
        take: 10,
      }),
    );

    const detailRes = await request(app)
      .get(`/api/v1/services/${serviceId}`)
      .set('Authorization', `Bearer ${customerToken}`);
    expect(detailRes.status).toBe(200);
    expect(detailRes.body.data.id).toBe(serviceId);

    const invalidIdRes = await request(app)
      .get('/api/v1/services/not-a-uuid')
      .set('Authorization', `Bearer ${customerToken}`);
    expect(invalidIdRes.status).toBe(422);
  });

  it('enforces customer scope and 6-digit PIN code validation on address creation', async () => {
    const techForbidden = await request(app)
      .post('/api/v1/customer/addresses')
      .set('Authorization', `Bearer ${technicianToken}`)
      .send({
        label: 'Home',
        line1: '12 MG Road',
        city: 'Bengaluru',
        state: 'Karnataka',
        postalCode: '560001',
      });
    expect(techForbidden.status).toBe(403);

    const badPin = await request(app)
      .post('/api/v1/customer/addresses')
      .set('Authorization', `Bearer ${customerToken}`)
      .send({
        label: 'Home',
        line1: '12 MG Road',
        city: 'Bengaluru',
        state: 'Karnataka',
        postalCode: '12AB',
      });
    expect(badPin.status).toBe(422);
    expect(badPin.body.error.code).toBe('VALIDATION_ERROR');

    mocks.customerFindFirst.mockResolvedValue({ id: customerId });
    mocks.addressCreate.mockResolvedValue({
      id: addressId,
      label: 'Home',
      line1: '12 MG Road',
      city: 'Bengaluru',
      state: 'Karnataka',
      postalCode: '560001',
    });

    const created = await request(app)
      .post('/api/v1/customer/addresses')
      .set('Authorization', `Bearer ${customerToken}`)
      .send({
        label: 'Home',
        line1: '12 MG Road',
        city: 'Bengaluru',
        state: 'Karnataka',
        postalCode: '560001',
      });
    expect(created.status).toBe(201);
    expect(created.body.data.postalCode).toBe('560001');

    mocks.addressFindFirst.mockResolvedValueOnce({ id: addressId, customerId });
    mocks.addressUpdate.mockResolvedValueOnce({
      id: addressId,
      label: 'Office',
      line1: '14 Residency Road',
      city: 'Bengaluru',
      state: 'Karnataka',
      postalCode: '560025',
    });
    const updated = await request(app)
      .patch(`/api/v1/customer/addresses/${addressId}`)
      .set('Authorization', `Bearer ${customerToken}`)
      .send({ label: 'Office', line1: '14 Residency Road', postalCode: '560025' });
    expect(updated.status).toBe(200);
    expect(updated.body.data.postalCode).toBe('560025');

    mocks.addressFindFirst.mockResolvedValueOnce({ id: addressId, customerId });
    mocks.bookingCount.mockResolvedValueOnce(1);
    const deleteBlocked = await request(app)
      .delete(`/api/v1/customer/addresses/${addressId}`)
      .set('Authorization', `Bearer ${customerToken}`);
    expect(deleteBlocked.status).toBe(409);

    mocks.addressFindFirst.mockResolvedValueOnce({ id: addressId, customerId });
    mocks.bookingCount.mockResolvedValueOnce(0);
    mocks.addressDelete.mockResolvedValueOnce({ id: addressId });
    const deleted = await request(app)
      .delete(`/api/v1/customer/addresses/${addressId}`)
      .set('Authorization', `Bearer ${customerToken}`);
    expect(deleted.status).toBe(204);
  });

  it('computes server tax/total, handles idempotent retries even near slot time, and catches concurrent P2002', async () => {
    const futureDate = new Date(Date.now() + 86_400_000);
    mocks.customerFindFirst.mockResolvedValue({ id: customerId });
    mocks.bookingFindFirst.mockResolvedValue(null);
    mocks.serviceFindFirst.mockResolvedValue({
      id: serviceId,
      name: 'AC deep service',
      basePrice: '799.00',
      taxRate: '18.00',
      requiredSkills: ['AC Technician'],
      coverage: [],
    });
    mocks.addressFindFirst.mockResolvedValue({
      id: addressId,
      postalCode: '560001',
      city: 'Bengaluru',
    });
    mocks.tx.booking.create.mockResolvedValue({
      id: 'booking-new-1',
      serviceId,
      addressId,
      scheduledAt: futureDate,
      idempotencyKey: 'booking-key-123456',
      estimatedPrice: 942.82,
      job: { id: jobId, assignments: [] },
      invoice: { id: 'inv-1', subtotal: 799, tax: 143.82, total: 942.82, items: [] },
    });
    mocks.tx.auditLog.create.mockResolvedValue({});
    mocks.tx.technician.findMany.mockResolvedValue([]);

    const created = await request(app)
      .post('/api/v1/bookings')
      .set('Authorization', `Bearer ${customerToken}`)
      .set('Idempotency-Key', 'booking-key-123456')
      .send({
        serviceId,
        addressId,
        scheduledAt: futureDate.toISOString(),
        instructions: 'Ring bell',
      });
    expect(created.status).toBe(201);
    expect(mocks.tx.booking.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          estimatedPrice: 942.82,
          invoice: {
            create: expect.objectContaining({
              subtotal: 799,
              tax: 143.82,
              total: 942.82,
            }),
          },
        }),
      }),
    );

    // Retry after response loss even if scheduledAt is now in the past
    const pastScheduledAt = new Date(Date.now() - 5_000);
    mocks.bookingFindFirst.mockResolvedValueOnce({
      id: 'booking-new-1',
      serviceId,
      addressId,
      scheduledAt: pastScheduledAt,
      idempotencyKey: 'booking-key-123456',
    });
    const retryRes = await request(app)
      .post('/api/v1/bookings')
      .set('Authorization', `Bearer ${customerToken}`)
      .set('Idempotency-Key', 'booking-key-123456')
      .send({
        serviceId,
        addressId,
        scheduledAt: pastScheduledAt.toISOString(),
      });
    expect(retryRes.status).toBe(200);
    expect(retryRes.body.duplicate).toBe(true);
    expect(retryRes.body.data.id).toBe('booking-new-1');

    // Reusing the same idempotency key with a different address returns 409 conflict
    mocks.bookingFindFirst.mockResolvedValueOnce({
      id: 'booking-new-1',
      serviceId,
      addressId,
      scheduledAt: futureDate,
      idempotencyKey: 'booking-key-123456',
    });
    const conflictRes = await request(app)
      .post('/api/v1/bookings')
      .set('Authorization', `Bearer ${customerToken}`)
      .set('Idempotency-Key', 'booking-key-123456')
      .send({
        serviceId,
        addressId: '11111111-1111-4111-8111-111111111111',
        scheduledAt: futureDate.toISOString(),
      });
    expect(conflictRes.status).toBe(409);
    expect(conflictRes.body.error.code).toBe('IDEMPOTENCY_CONFLICT');

    // Concurrent P2002 race falls back to saved booking
    mocks.bookingFindFirst
      .mockResolvedValueOnce(null)
      .mockResolvedValueOnce({ id: 'booking-race-1', idempotencyKey: 'booking-key-race-1' });
    mocks.tx.booking.create.mockRejectedValueOnce({ code: 'P2002' });
    const raceRes = await request(app)
      .post('/api/v1/bookings')
      .set('Authorization', `Bearer ${customerToken}`)
      .set('Idempotency-Key', 'booking-key-race-1')
      .send({
        serviceId,
        addressId,
        scheduledAt: futureDate.toISOString(),
      });
    expect(raceRes.status).toBe(200);
    expect(raceRes.body.duplicate).toBe(true);
    expect(raceRes.body.data.id).toBe('booking-race-1');
  });

  it('allows eligible technician to find and claim an opportunity for a business-wide service without coverage rows', async () => {
    const eligibleTech = {
      id: technicianId,
      userId: 'technician-user-1',
      businessId,
      skills: ['AC Technician'],
      available: true,
      verificationStatus: 'APPROVED',
      profileCompletedAt: new Date(),
      locationLat: 12.97,
      locationLng: 77.59,
      documents: [
        { type: 'IDENTITY', status: 'APPROVED' },
        { type: 'ADDRESS', status: 'APPROVED' },
        { type: 'LIVE_SELFIE', status: 'APPROVED' },
      ],
      serviceAreas: [
        {
          serviceAreaId,
          active: true,
          serviceArea: { id: serviceAreaId, active: true, postalCodes: ['560001'] },
        },
      ],
    };
    const job = {
      id: jobId,
      bookingId: 'booking-1',
      status: 'PENDING',
      priority: 'NORMAL',
      booking: {
        customerId,
        scheduledAt: new Date(Date.now() + 86_400_000),
        estimatedPrice: 942.82,
        customer: { userId: 'customer-user-1' },
        service: {
          id: serviceId,
          name: 'AC deep service',
          durationMinutes: 60,
          requiredSkills: ['AC Technician'],
          category: { name: 'AC & HVAC' },
          coverage: [],
        },
        address: {
          city: 'Bengaluru',
          state: 'Karnataka',
          postalCode: '560001',
          latitude: 12.971,
          longitude: 77.594,
        },
      },
    };
    mocks.technicianFindFirst.mockResolvedValue(eligibleTech);
    mocks.jobFindMany.mockResolvedValue([job]);

    const oppRes = await request(app)
      .get('/api/v1/technician/opportunities')
      .set('Authorization', `Bearer ${technicianToken}`);
    expect(oppRes.status).toBe(200);
    expect(oppRes.body.data).toHaveLength(1);
    expect(oppRes.body.data[0].id).toBe(jobId);

    mocks.tx.technician.findFirst.mockResolvedValue(eligibleTech);
    mocks.tx.$queryRaw.mockResolvedValue([{ id: jobId }]);
    mocks.tx.job.findFirst.mockResolvedValue(job);
    mocks.tx.jobAssignment.findMany.mockResolvedValue([]);
    mocks.tx.jobAssignment.create.mockResolvedValue({ id: 'assign-1', jobId, technicianId });
    mocks.tx.job.update.mockResolvedValue({ id: jobId, status: 'ASSIGNED' });
    mocks.tx.booking.update.mockResolvedValue({});
    mocks.tx.jobStatusHistory.create.mockResolvedValue({});
    mocks.tx.notification.createMany.mockResolvedValue({ count: 2 });
    mocks.tx.auditLog.create.mockResolvedValue({});

    const claimRes = await request(app)
      .post(`/api/v1/technician/opportunities/${jobId}/claim`)
      .set('Authorization', `Bearer ${technicianToken}`);
    expect(claimRes.status).toBe(201);
    expect(claimRes.body.data.job.status).toBe('ASSIGNED');
  });

  it('lets a manager identify unassigned bookings with address/PIN and rejects customer/technician access', async () => {
    mocks.customerCount.mockResolvedValue(1);
    mocks.technicianCount.mockResolvedValue(0);
    mocks.bookingCount.mockResolvedValue(1);
    mocks.jobCount.mockResolvedValue(1);
    mocks.paymentFindMany.mockResolvedValue([]);
    mocks.paymentAggregate.mockResolvedValue({ _sum: { amount: 0 } });
    mocks.payoutRequestCount.mockResolvedValue(0);
    mocks.supportTicketCount.mockResolvedValue(0);
    mocks.bookingFindMany.mockResolvedValue([]);
    mocks.jobFindMany.mockResolvedValue([
      {
        id: jobId,
        status: 'PENDING',
        assignments: [],
        booking: {
          id: 'booking-unassigned',
          status: 'PENDING',
          scheduledAt: new Date(Date.now() + 86_400_000),
          estimatedPrice: '942.82',
          customer: { user: { name: 'Riya Sen' } },
          service: {
            name: 'AC deep service',
            requiredSkills: ['AC Technician'],
            category: { name: 'AC & HVAC' },
          },
          address: { city: 'Bengaluru', state: 'Karnataka', postalCode: '560001' },
        },
      },
    ]);

    const dashboardRes = await request(app)
      .get('/api/v1/admin/dashboard')
      .set('Authorization', `Bearer ${managerToken}`);
    expect(dashboardRes.status).toBe(200);
    expect(dashboardRes.body.data.unassignedJobs).toBe(1);

    const jobsRes = await request(app)
      .get('/api/v1/admin/jobs')
      .set('Authorization', `Bearer ${managerToken}`);
    expect(jobsRes.status).toBe(200);
    expect(jobsRes.body.data).toHaveLength(1);
    expect(jobsRes.body.data[0].assignments).toEqual([]);
    expect(jobsRes.body.data[0].booking.address.postalCode).toBe('560001');

    const customerForbidden = await request(app)
      .get('/api/v1/admin/jobs')
      .set('Authorization', `Bearer ${customerToken}`);
    expect(customerForbidden.status).toBe(403);
  });

  it('lets a manager create and update fixed/range service pricing and supports customer range filtering', async () => {
    mocks.categoryFindFirst.mockResolvedValue({ id: categoryId, businessId });
    mocks.serviceAreaCount.mockResolvedValue(1);
    mocks.serviceFindFirst.mockResolvedValue(null);
    mocks.tx.service.create.mockResolvedValue({
      id: serviceId,
      businessId,
      categoryId,
      name: 'Leak inspection & repair',
      description: 'Inspect tap, valve and concealed pipe leaks',
      pricingType: 'RANGE',
      basePrice: '499.00',
      maxPrice: '899.00',
      durationMinutes: 45,
      taxRate: '18.00',
      requiredSkills: ['Plumber'],
      active: true,
      category: { id: categoryId, name: 'Plumbing' },
      coverage: [],
    });

    const invalidRange = await request(app)
      .post('/api/v1/admin/services')
      .set('Authorization', `Bearer ${managerToken}`)
      .send({
        categoryId,
        name: 'Leak inspection & repair',
        description: 'Inspect tap, valve and concealed pipe leaks',
        pricingType: 'RANGE',
        basePrice: 900,
        maxPrice: 500,
        durationMinutes: 45,
        taxRate: 18,
      });
    expect(invalidRange.status).toBe(422);
    expect(invalidRange.body.error.code).toBe('INVALID_PRICE_RANGE');

    const created = await request(app)
      .post('/api/v1/admin/services')
      .set('Authorization', `Bearer ${managerToken}`)
      .send({
        categoryId,
        name: 'Leak inspection & repair',
        description: 'Inspect tap, valve and concealed pipe leaks',
        pricingType: 'RANGE',
        basePrice: 499,
        maxPrice: 899,
        durationMinutes: 45,
        taxRate: 18,
        requiredSkills: ['Plumber'],
        serviceAreaIds: [serviceAreaId],
      });
    expect(created.status).toBe(201);
    expect(created.body.data.pricingType).toBe('RANGE');
    expect(mocks.tx.service.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          pricingType: 'RANGE',
          basePrice: 499,
          maxPrice: 899,
        }),
      }),
    );

    mocks.serviceFindFirst
      .mockResolvedValueOnce({
        id: serviceId,
        businessId,
        categoryId,
        name: 'Leak inspection & repair',
        pricingType: 'RANGE',
        basePrice: '499.00',
        maxPrice: '899.00',
      })
      .mockResolvedValueOnce(null);
    mocks.tx.service.update.mockResolvedValue({
      id: serviceId,
      pricingType: 'FIXED',
      basePrice: '699.00',
      maxPrice: null,
    });

    const patchedFixed = await request(app)
      .patch(`/api/v1/admin/services/${serviceId}`)
      .set('Authorization', `Bearer ${managerToken}`)
      .send({ pricingType: 'FIXED', basePrice: 699 });
    expect(patchedFixed.status).toBe(200);
    expect(mocks.tx.service.update).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          pricingType: 'FIXED',
          basePrice: 699,
          maxPrice: null,
        }),
      }),
    );

    mocks.serviceFindMany.mockResolvedValue([]);
    mocks.serviceCount.mockResolvedValue(0);
    const filtered = await request(app)
      .get('/api/v1/services?pricingType=RANGE&minPrice=600&maxPrice=900')
      .set('Authorization', `Bearer ${customerToken}`);
    expect(filtered.status).toBe(200);
    expect(mocks.serviceFindMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: expect.objectContaining({
          pricingType: 'RANGE',
          AND: expect.arrayContaining([
            { OR: [{ basePrice: { gte: 600 } }, { pricingType: 'RANGE', maxPrice: { gte: 600 } }] },
            { basePrice: { lte: 900 } },
          ]),
        }),
      }),
    );
  });
});
