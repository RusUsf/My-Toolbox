import { startLab } from './lab.mjs';

const requested = process.argv.find(value => value.startsWith('--provider='))?.split('=')[1] || 'mock';
const lab = await startLab({ provider: requested });
console.log(JSON.stringify({ status: 'ready', provider: lab.provider, ...lab.origins }));
const stop = async () => { await lab.stop(); process.exit(0); };
process.once('SIGINT', stop);
process.once('SIGTERM', stop);
