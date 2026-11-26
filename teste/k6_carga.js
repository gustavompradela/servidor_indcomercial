import http from 'k6/http';
import { check, sleep, group } from 'k6';
import { Rate, Trend } from 'k6/metrics';

const falhas = new Rate('requisicoes_falhas');
const latenciaDb = new Trend('latencia_db');
const latenciaLeve = new Trend('latencia_leve');

export const options = {
  stages: [
    { duration: '10s', target: 20 },
    { duration: '15s', target: 50 },
    { duration: '20s', target: 100 },
    { duration: '15s', target: 50 },
    { duration: '10s', target: 0 },
  ],
  thresholds: {
    requisicoes_falhas: ['rate<0.01'],
    http_req_duration: ['p(95)<300'],
    latencia_db: ['p(95)<500'],
    latencia_leve: ['p(95)<100'],
  },
};

const BASE_URL = 'http://127.0.0.1:9000';

export default function () {
  group('Endpoints Leves (sem DB)', function () {
    let res = http.get(`${BASE_URL}/health`);
    check(res, { 'health 200': (r) => r.status === 200 });
    falhas.add(res.status !== 200);
    latenciaLeve.add(res.timings.duration);

    res = http.get(`${BASE_URL}/healthz`);
    check(res, { 'healthz 200': (r) => r.status === 200 });
    falhas.add(res.status !== 200);
    latenciaLeve.add(res.timings.duration);

    res = http.get(`${BASE_URL}/v1/version`);
    check(res, { 'version 200': (r) => r.status === 200 });
    falhas.add(res.status !== 200);
    latenciaLeve.add(res.timings.duration);
  });

  group('Endpoints com Banco', function () {
    let res = http.get(`${BASE_URL}/v1/usuarios?limit=5`, {
      tags: { name: 'usuarios_list' },
    });
    check(res, { 'usuarios list 200': (r) => r.status === 200 });
    falhas.add(res.status !== 200);
    latenciaDb.add(res.timings.duration);

    res = http.post(
      `${BASE_URL}/v1/usuarios/login`,
      JSON.stringify({ usuario: 'admin', senha: 'admin' }),
      { headers: { 'Content-Type': 'application/json' } }
    );
    check(res, { 'login respondeu': (r) => r.status === 200 || r.status === 401 });
    falhas.add(res.status !== 200 && res.status !== 401);
    latenciaDb.add(res.timings.duration);
  });

  sleep(Math.random() * 0.5 + 0.2);
}
