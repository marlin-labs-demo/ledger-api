import { createApp } from './routes.js';

const port = Number(process.env.PORT ?? 3000);

createApp().listen(port, () => {
  console.log(`ledger-api listening on :${port}`);
});
