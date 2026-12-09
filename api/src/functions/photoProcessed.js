// POST /api/internal/photo-processed
// Called by the AWS Lambda (not by browsers) after it made a thumbnail.
// This is where the two clouds talk to each other.
// The caller proves its identity with a shared secret (Key Vault on Azure,
// Secrets Manager on AWS), compared in constant time.
import { app } from '@azure/functions';
import { timingSafeEqual } from 'node:crypto';
import { items } from '../lib/db.js';
import { handle, json } from '../lib/http.js';

function secretMatches(given) {
  const expected = Buffer.from(process.env.CALLBACK_SECRET || '');
  const actual = Buffer.from(String(given || ''));
  return expected.length > 0 && expected.length === actual.length && timingSafeEqual(expected, actual);
}

app.http('photoProcessed', {
  methods: ['POST'],
  authLevel: 'anonymous',
  route: 'internal/photo-processed',
  handler: handle(async (request, context) => {
    if (!secretMatches(request.headers.get('x-callback-secret'))) {
      context.warn('photo-processed: bad or missing callback secret');
      return json(401, { error: 'Unauthorized' });
    }

    const body = await request.json().catch(() => ({}));
    const id = String(body.itemId || '');
    const { resource: item } = await items.item(id, id).read();
    if (!item) return json(404, { error: 'Item not found' });

    item.photo = {
      status: 'ready',
      originalKey: body.originalKey,
      thumbnailKey: body.thumbnailKey,
      width: body.width,
      height: body.height,
    };
    await items.item(id, id).replace(item);
    context.log(`Photo ready for item ${id}`);
    return json(200, { ok: true });
  }),
});
