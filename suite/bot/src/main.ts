// The menu bot of all hotels, see hotels.ts. The hotel this copy was installed with has its settings in the environment (setup/base.rb).
import { createServer } from 'node:http';
import { createCallsHandler } from './calls.ts';
import { loadConfig } from './config.ts';
import { askHotels, Hotels, openHotel } from './hotels.ts';

const { chatwootUrl, port } = loadConfig();
const key = process.env.CALL_SECRET?.trim() ?? '';
const own = openHotel(process.env);
const hotels = new Hotels(own, chatwootUrl, () => askHotels(chatwootUrl, key), process.env.DATA_DIR ?? '/data');

const calls = createCallsHandler(key, process.env.CALL_RELAY_HOST?.trim() ?? '', (req) => hotels.person(req));
createServer(hotels.listener(calls)).listen(port, () => console.log(`menu bot listening on ${port}; hotel ${own.id} (${own.about})`));

// Trouble in one hotel never stops the next one.
const each = (what: 'tick' | 'ticketsTick') => {
  for (const hotel of hotels.all()) void hotel[what]().catch((error: unknown) => console.log(`hotel ${hotel.id} ${what}: ${String(error)}`));
};
if (key) {
  const look = async () => { const ok = await hotels.refresh(); setTimeout(() => void look(), ok ? 60_000 : 10_000); };
  void look();
}
setInterval(() => each('tick'), 30_000);
setInterval(() => each('ticketsTick'), 60_000);
