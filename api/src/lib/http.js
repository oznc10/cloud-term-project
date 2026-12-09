import { AuthError } from './auth.js';

export const json = (status, body) => ({ status, jsonBody: body });

/** Wraps a handler: turns AuthError into 401 and anything else into 500. */
export function handle(fn) {
  return async (request, context) => {
    try {
      return await fn(request, context);
    } catch (err) {
      if (err instanceof AuthError) {
        context.warn(`401: ${err.message}`);
        return json(401, { error: 'Unauthorized' });
      }
      context.error(err);
      return json(500, { error: 'Internal error' });
    }
  };
}
