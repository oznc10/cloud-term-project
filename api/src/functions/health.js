// GET /api/health - no sign-in needed; used to check the deployment.
import { app } from '@azure/functions';

app.http('health', {
  methods: ['GET'],
  authLevel: 'anonymous',
  route: 'health',
  handler: async () => ({ jsonBody: { status: 'ok', time: new Date().toISOString() } }),
});
