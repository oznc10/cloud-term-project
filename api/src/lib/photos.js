// Pre-signed S3 URLs. The browser never gets AWS credentials: the API signs a
// URL (AWS Signature V4, with the small `aws4` library) that allows exactly ONE
// operation on ONE object for a few minutes.
// AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY come from the environment; in Azure
// they are Key Vault references resolved by the Functions platform.
import aws4 from 'aws4';

const bucket = process.env.PHOTOS_BUCKET;
const region = process.env.PHOTOS_REGION;
const host = `${bucket}.s3.${region}.amazonaws.com`;

export const ALLOWED_TYPES = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp' };

function presign(method, key, expiresSeconds) {
  const signed = aws4.sign(
    {
      host,
      method,
      path: `/${key}?X-Amz-Expires=${expiresSeconds}`,
      service: 's3',
      region,
      signQuery: true, // signature goes into the URL, not a header
    },
    {
      accessKeyId: process.env.AWS_ACCESS_KEY_ID,
      secretAccessKey: process.env.AWS_SECRET_ACCESS_KEY,
    }
  );
  return `https://${host}${signed.path}`;
}

/** URL the browser PUTs the original photo to (valid 5 minutes). */
export async function uploadUrl(itemId, contentType) {
  const key = `uploads/${itemId}.${ALLOWED_TYPES[contentType]}`;
  return { key, url: presign('PUT', key, 300) };
}

/** URL the browser can GET a stored photo from (valid 1 hour). */
export async function viewUrl(key) {
  return presign('GET', key, 3600);
}
