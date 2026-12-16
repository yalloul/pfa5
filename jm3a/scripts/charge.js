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
export function setup() {
  const origin = __ENV.JM3A_TEST_ORIGIN || 'http://gateway:8080';
  const token=http.post(origin+'/auth/realms/jm3a/protocol/openid-connect/token',
    {client_id:'jm3a-app',grant_type:'password',username:'nadia',password:__ENV.JM3A_TEST_PASSWORD});
  return token.json('access_token');
}
export default function (token) {
  const origin = __ENV.JM3A_TEST_ORIGIN || 'http://gateway:8080';
  for (const endpoint of ['/api/orders/slots/list', '/api/catalog/products']) {
    const response = http.get(origin + endpoint,{headers:{Authorization:'Bearer '+token}});
    check(response, { 'liste JSON disponible': (r) => r.status === 200 && Array.isArray(r.json()) });
  }
}
