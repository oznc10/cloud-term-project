// Copy to config.js for local development (deploy scripts generate it).
// Every value here is PUBLIC information, not a secret.
window.APP_CONFIG = {
  tenantId: '<tenant-id>',          // terraform output tenant_id
  clientId: '<client-id>',          // terraform output client_id
  apiScope: 'api://<client-id>/access_as_user',
  apiBaseUrl: 'https://func-kayip-xxxxxx.azurewebsites.net/api',
  gaMeasurementId: '',              // G-XXXXXXX, empty = analytics off
};
