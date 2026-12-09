# -----------------------------------------------------------------------------
# Microsoft Entra ID: one app registration that is BOTH
#   - the single-page app users sign in to (front end, MSAL.js), and
#   - the protected API (the backend accepts only tokens issued for it).
#
# Flow: browser signs the user in -> gets an access token for
#       api://<client-id>/access_as_user -> sends it as "Authorization: Bearer"
#       -> the backend validates signature, issuer, audience and scope.
# -----------------------------------------------------------------------------

data "azuread_client_config" "current" {}

locals {
  # Fixed id of the "access_as_user" scope (any UUID, must stay stable).
  api_scope_id = "a27f029c-5a23-446d-9d43-c9bc36282fda"

  # Well-known Microsoft Graph ids (same in every tenant)
  msgraph_app_id    = "00000003-0000-0000-c000-000000000000"
  msgraph_user_read = "e1fe6dd8-ba31-4d61-89e7-88639da4683d" # delegated User.Read
}

resource "azuread_application" "app" {
  display_name     = "kampus-kayip-esya"
  sign_in_audience = "AzureADMyOrg" # only accounts of this tenant may sign in
  owners           = [data.azuread_client_config.current.object_id]

  # The API side: what the backend expects in tokens
  api {
    requested_access_token_version = 2 # v2 tokens: aud = client id

    oauth2_permission_scope {
      id                         = local.api_scope_id
      value                      = "access_as_user"
      type                       = "User"
      enabled                    = true
      admin_consent_display_name = "Use Kampus Kayip Esya API"
      admin_consent_description  = "Allows the app to call the Kampus Kayip Esya API on behalf of the signed-in user."
      user_consent_display_name  = "Use Kampus Kayip Esya"
      user_consent_description   = "Allows the app to call the Kampus Kayip Esya API on your behalf."
    }
  }

  # The browser side: where Entra may send the user back after sign-in.
  # SPA = authorization code flow with PKCE, no client secret needed.
  single_page_application {
    # Local dev + the deployed site
    redirect_uris = concat(var.spa_redirect_uris, ["${local.web_origin}/"])
  }

  # Basic profile of the signed-in user (name, e-mail)
  required_resource_access {
    resource_app_id = local.msgraph_app_id
    resource_access {
      id   = local.msgraph_user_read
      type = "Scope"
    }
  }

  lifecycle {
    # Managed by azuread_application_identifier_uri below
    ignore_changes = [identifier_uris]
  }
}

# "api://<client-id>" - the name the front end uses to ask for an API token
resource "azuread_application_identifier_uri" "api" {
  application_id = azuread_application.app.id
  identifier_uri = "api://${azuread_application.app.client_id}"
}

# The app's identity inside this tenant (needed so users can sign in to it)
resource "azuread_service_principal" "app" {
  client_id = azuread_application.app.client_id
  owners    = [data.azuread_client_config.current.object_id]
}
