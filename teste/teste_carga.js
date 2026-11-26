/**
 * Script de Teste de Carga e Conectividade Simultanea para o Servidor Delphi/Horse
 * Correcao: IPv4 (127.0.0.1) + Health sem DB + LRepo liberado antes do JSON
 */

const BASE_URL = 'http://127.0.0.1:9000';

const ENDPOINTS = [
  { path: '/health', method: 'GET', db: false },
  { path: '/healthz', method: 'GET', db: false },
  { path: '/v1/version', method: 'GET', db: false },
  { path: '/v1/usuarios/login', method: 'POST', db: true,
    body: { usuario: 'teste_carga', senha: '123' } }
];

const CONCURRENT_USERS = 30;
const TEST_DURATION_MS = 8000;

const sleep = (ms) => new Promise(resolve => setTimeout(resolve, ms));

async function runWorker(workerId, stats, stopSignal) {
  while (!stopSignal.stop) {
    const endpoint = ENDPOINTS[Math.floor(Math.random() * ENDPOINTS.length)];
    const url = `${BASE_URL}${endpoint.path}`;

    const startTime = performance.now();
    try {
      const options = {
        method: endpoint.method,
        headers: { 'Content-Type': 'application/json' },
        signal: AbortSignal.timeout(5000)
      };

      if (endpoint.method === 'POST') {
        options.body = JSON.stringify(endpoint.body);
      }

      const response = await fetch(url, options);
      const duration = performance.now() - startTime;

      stats.total++;
      stats.latencies.push(duration);

      if (response.ok || response.status === 401) {
        stats.success++;
      } else {
        stats.failed++;
      }
    } catch (error) {
      stats.total++;
      stats.failed++;
      stats.errors.push(error.message);
    }

    await sleep(Math.floor(Math.random() * 80) + 30);
  }
}

async function runTest() {
  console.log('====================================================');
  console.log(' TESTE DE CARGA COM CORRECOES (POOL 120 + HEALTH LEVE)');
  console.log('====================================================');
  console.log(`Alvo:                 ${BASE_URL}`);
  console.log(`Conexoes Simultaneas: ${CONCURRENT_USERS}`);
  console.log(`Duracao:              ${TEST_DURATION_MS / 1000}s`);
  console.log('----------------------------------------------------');

  const stats = {
    total: 0,
    success: 0,
    failed: 0,
    latencies: [],
    errors: []
  };

  const stopSignal = { stop: false };
  const workers = [];

  for (let i = 0; i < CONCURRENT_USERS; i++) {
    workers.push(runWorker(i, stats, stopSignal));
  }

  await new Promise(resolve => setTimeout(resolve, TEST_DURATION_MS));
  stopSignal.stop = true;

  await Promise.all(workers);

  const totalTimeSec = TEST_DURATION_MS / 1000;
  const reqPerSec = (stats.total / totalTimeSec).toFixed(2);
  const avgLatency = stats.latencies.length > 0
    ? (stats.latencies.reduce((a, b) => a + b, 0) / stats.latencies.length).toFixed(2)
    : 0;
  const minLatency = stats.latencies.length > 0 ? Math.min(...stats.latencies).toFixed(2) : 0;
  const maxLatency = stats.latencies.length > 0 ? Math.max(...stats.latencies).toFixed(2) : 0;

  const p95 = stats.latencies.length > 0
    ? stats.latencies.sort((a, b) => a - b)[Math.floor(stats.latencies.length * 0.95)].toFixed(2)
    : 0;

  console.log('====================================================');
  console.log('               RESULTADO DO TESTE                  ');
  console.log('====================================================');
  console.log(`Total de Requisicoes:     ${stats.total}`);
  console.log(`Sucesso (2xx/4xx ok):     ${stats.success}`);
  console.log(`Falhas / Erros:           ${stats.failed}`);
  console.log(`Taxa de Sucesso:          ${((stats.success / stats.total) * 100).toFixed(2)}%`);
  console.log(`Requisicoes por Segundo:  ${reqPerSec} req/s`);
  console.log('----------------------------------------------------');
  console.log('Tempos de Resposta (Latencia):');
  console.log(`  Minima:  ${minLatency} ms`);
  console.log(`  Media:   ${avgLatency} ms`);
  console.log(`  Maxima:  ${maxLatency} ms`);
  console.log(`  P95:     ${p95} ms`);
  console.log('====================================================');

  if (stats.errors.length > 0) {
    console.log('\nAmostra de erros:');
    const uniqueErrors = [...new Set(stats.errors)].slice(0, 5);
    uniqueErrors.forEach(err => console.log(` - ${err}`));
  }

  if (stats.failed / stats.total > 0.1) {
    console.log('\n*** ALTA TAXA DE FALHAS - Verifique se o servidor foi recompilado ***');
  }
}

runTest();
