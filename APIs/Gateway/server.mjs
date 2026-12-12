import { startLab } from './lab.mjs';

const lab = await startLab();
console.log(JSON.stringify({ status: 'ready', ...lab.origins }));
const stop = async () => { await lab.stop(); process.exit(0); };
process.once('SIGINT', stop);
process.once('SIGTERM', stop);
