import { beforeEach, describe, expect, it, vi } from 'vitest';
import request from 'supertest';

const mocks = vi.hoisted(() => ({
  serviceFindMany: vi.fn(),
}));

vi.mock('./db.js', () => ({
  db: {
    service: { findMany: mocks.serviceFindMany },
  },
}));

import { app } from './app.js';
import { signAccess } from './security.js';

const token = signAccess({
  userId: 'customer-user-1',
  businessId: 'f07de076-8e61-4268-bf0b-d2b0856c738c',
  role: 'CUSTOMER',
  permissions: [],
});

describe('live service assistant', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    process.env.AI_PROVIDER_URL = 'https://ai.example.test/responses';
    process.env.AI_PROVIDER_KEY = 'test-provider-key';
    process.env.AI_MODEL = 'fieldops-test-model';
    mocks.serviceFindMany.mockResolvedValue([
      {
        name: 'AC Inspection',
        description: 'Cooling and airflow inspection',
        basePrice: 499,
        pricingType: 'FIXED',
        requiredSkills: ['AC Technician'],
      },
    ]);
  });

  it('normalizes provider JSON and only returns a catalog service', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn().mockResolvedValue(
        new Response(
          JSON.stringify({
            output_text: JSON.stringify({
              reply: 'An AC inspection is the safest next step.',
              recommendedService: 'AC Inspection',
              urgency: 'normal',
            }),
          }),
          { status: 200, headers: { 'Content-Type': 'application/json' } },
        ),
      ),
    );

    const response = await request(app)
      .post('/api/v1/ai/assist')
      .set('Authorization', `Bearer ${token}`)
      .send({
        task: 'service_recommendation',
        content: 'My AC is not cooling',
        conversation: [{ role: 'assistant', content: 'How can I help?' }],
      });

    expect(response.status).toBe(200);
    expect(response.body.data).toMatchObject({
      reply: 'An AC inspection is the safest next step.',
      recommendedService: 'AC Inspection',
      urgency: 'normal',
      live: true,
    });
    const providerBody = JSON.parse(
      (vi.mocked(fetch).mock.calls[0][1] as RequestInit).body as string,
    );
    expect(providerBody.input).toContain('AVAILABLE_SERVICES');
    expect(providerBody.input).toContain('AC Inspection');
  });

  it('does not expose a provider-invented service', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn().mockResolvedValue(
        new Response(
          JSON.stringify({
            choices: [
              {
                message: {
                  content: JSON.stringify({
                    reply: 'A specialist should inspect this.',
                    recommendedService: 'Imaginary Premium Repair',
                    urgency: 'urgent',
                  }),
                },
              },
            ],
          }),
          { status: 200, headers: { 'Content-Type': 'application/json' } },
        ),
      ),
    );

    const response = await request(app)
      .post('/api/v1/ai/assist')
      .set('Authorization', `Bearer ${token}`)
      .send({ task: 'service_recommendation', content: 'Something is broken' });

    expect(response.status).toBe(200);
    expect(response.body.data.recommendedService).toBe('');
  });
});
