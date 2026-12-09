// Found items API. Every route requires a valid Entra ID access token.
//
//   GET  /api/items             list items (newest first), with photo URLs
//   POST /api/items             report a found item (+ get a photo upload URL)
//   POST /api/items/{id}/claim  claim an item ("this is mine")
//
// authLevel 'anonymous' only means "no Azure Functions key"; the real check
// is requireUser(), which validates the Entra ID token.
import { app } from '@azure/functions';
import { randomUUID } from 'node:crypto';
import { requireUser } from '../lib/auth.js';
import { items } from '../lib/db.js';
import { handle, json } from '../lib/http.js';
import { ALLOWED_TYPES, uploadUrl, viewUrl } from '../lib/photos.js';

const CATEGORIES = ['electronics', 'wallet', 'keys', 'card', 'bag', 'clothing', 'book', 'other'];

async function withPhotoUrls(item) {
  if (item.photo?.thumbnailKey) {
    item.photo.thumbnailUrl = await viewUrl(item.photo.thumbnailKey);
    item.photo.originalUrl = await viewUrl(item.photo.originalKey);
  }
  return item;
}

app.http('listItems', {
  methods: ['GET'],
  authLevel: 'anonymous',
  route: 'items',
  handler: handle(async (request) => {
    await requireUser(request);
    const { resources } = await items.items
      .query('SELECT * FROM c ORDER BY c.createdAt DESC')
      .fetchAll();
    return json(200, await Promise.all(resources.map(withPhotoUrls)));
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
    const photoType = ALLOWED_TYPES[body.photoContentType] ? body.photoContentType : null;
    if (!title || !location) {
      return json(400, { error: 'title and location are required' });
    }

    const id = randomUUID();
    let upload = null;
    if (photoType) {
      upload = await uploadUrl(id, photoType); // browser uploads straight to S3
    }

    const item = {
      id,
      title,
      description,
      location,
      category,
      status: 'open', // open -> claimed
      photo: upload ? { status: 'processing', originalKey: upload.key } : null,
      reportedBy: { id: user.id, name: user.name },
      createdAt: new Date().toISOString(),
    };
    await items.items.create(item);
    return json(201, { item, uploadUrl: upload?.url ?? null });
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
    return json(200, await withPhotoUrls(saved));
  }),
});
