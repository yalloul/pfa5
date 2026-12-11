import http from 'k6/http';
import { check } from 'k6';

export const options = {
  vus: 15,
  duration: '15s',
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<500'],
    checks: ['rate>0.99'],
  },
};
export default function () {
  const origin = __ENV.JM3A_TEST_ORIGIN || 'http://gateway:8080';
  for (const endpoint of ['/api/orders/slots/list', '/api/catalog/products']) {
    const response = http.get(origin + endpoint);
    check(response, { 'liste JSON disponible': (r) => r.status === 200 && Array.isArray(r.json()) });
  }
}
