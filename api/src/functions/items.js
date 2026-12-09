// Found items API. Every route requires a valid Entra ID access token.
//
//   GET  /api/items             list items (newest first)
//   POST /api/items             report a found item
//   POST /api/items/{id}/claim  claim an item ("this is mine")
//
// authLevel 'anonymous' only means "no Azure Functions key"; the real check
// is requireUser(), which validates the Entra ID token.
import { app } from '@azure/functions';
import { randomUUID } from 'node:crypto';
import { requireUser } from '../lib/auth.js';
import { items } from '../lib/db.js';
import { handle, json } from '../lib/http.js';

const CATEGORIES = ['electronics', 'wallet', 'keys', 'card', 'bag', 'clothing', 'book', 'other'];

app.http('listItems', {
  methods: ['GET'],
  authLevel: 'anonymous',
  route: 'items',
  handler: handle(async (request) => {
    await requireUser(request);
    const { resources } = await items.items
      .query('SELECT * FROM c ORDER BY c.createdAt DESC')
      .fetchAll();
    return json(200, resources);
  }),
});

app.http('createItem', {
  methods: ['POST'],
  authLevel: 'anonymous',
  route: 'items',
  handler: handle(async (request) => {
    const user = await requireUser(request);
    const body = await request.json().catch(() => ({}));

    const title = String(body.title || '').trim().slice(0, 100);
    const location = String(body.location || '').trim().slice(0, 100);
    const description = String(body.description || '').trim().slice(0, 500);
    const category = CATEGORIES.includes(body.category) ? body.category : 'other';
    if (!title || !location) {
      return json(400, { error: 'title and location are required' });
    }

    const item = {
      id: randomUUID(),
      title,
      description,
      location,
      category,
      status: 'open', // open -> claimed
      photo: null, // filled in by the upload flow (next step)
      reportedBy: { id: user.id, name: user.name },
      createdAt: new Date().toISOString(),
    };
    await items.items.create(item);
    return json(201, item);
  }),
});

app.http('claimItem', {
  methods: ['POST'],
  authLevel: 'anonymous',
  route: 'items/{id}/claim',
  handler: handle(async (request) => {
    const user = await requireUser(request);
    const id = request.params.id;

    const { resource: item } = await items.item(id, id).read();
    if (!item) return json(404, { error: 'Item not found' });
    if (item.status === 'claimed') return json(409, { error: 'Item already claimed' });

    item.status = 'claimed';
    item.claimedBy = { id: user.id, name: user.name };
    item.claimedAt = new Date().toISOString();
    const { resource: saved } = await items.item(id, id).replace(item);
    return json(200, saved);
  }),
});
