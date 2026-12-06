// Validates the Entra ID access token sent by the front end.
//
// The browser sends:  Authorization: Bearer <JWT>
// A JWT is signed by Microsoft. We check that:
//   1. the signature is valid (Microsoft's public keys, fetched from JWKS URL)
//   2. iss  = our tenant        (issued by OUR Entra ID)
//   3. aud  = our client id     (issued FOR this API, not for another app)
//   4. exp  is in the future    (not expired; jose checks this)
//   5. scp contains "access_as_user" (the user allowed the app to call the API)
import { createRemoteJWKSet, jwtVerify } from 'jose';

const tenantId = process.env.AUTH_TENANT_ID;
const clientId = process.env.AUTH_CLIENT_ID;
const REQUIRED_SCOPE = 'access_as_user';

// Microsoft's public signing keys; jose caches them between calls.
const jwks = createRemoteJWKSet(
  new URL(`https://login.microsoftonline.com/${tenantId}/discovery/v2.0/keys`)
);

export class AuthError extends Error {}

/** Returns the signed-in user, or throws AuthError. */
export async function requireUser(request) {
  const header = request.headers.get('authorization') || '';
  const match = header.match(/^Bearer (.+)$/i);
  if (!match) throw new AuthError('Missing bearer token');

  let payload;
  try {
    ({ payload } = await jwtVerify(match[1], jwks, {
      issuer: `https://login.microsoftonline.com/${tenantId}/v2.0`,
      audience: clientId,
    }));
  } catch (err) {
    throw new AuthError(`Invalid token: ${err.code || err.message}`);
  }

  const scopes = String(payload.scp || '').split(' ');
  if (!scopes.includes(REQUIRED_SCOPE)) {
    throw new AuthError(`Missing scope ${REQUIRED_SCOPE}`);
  }

  return {
    id: payload.oid, // stable user id in Entra ID
    name: payload.name || payload.preferred_username || 'Unknown',
  };
}
