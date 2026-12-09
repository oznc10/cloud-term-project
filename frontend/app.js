// Kampus Kayip Esya - front end (plain JavaScript, no build step)
//
// 1. Sign in with Microsoft Entra ID (MSAL.js, authorization code + PKCE)
// 2. Get an access token for our API (scope api://<client-id>/access_as_user)
// 3. Call the Azure Functions API with "Authorization: Bearer <token>"
// 4. Upload photos straight to AWS S3 with the pre-signed URL the API returns
// 5. Send Google Analytics 4 events (custom event: report_found_item)

const cfg = window.APP_CONFIG;
const $ = (sel) => document.querySelector(sel);

const CATEGORY_LABELS = {
  wallet: 'Cüzdan', keys: 'Anahtar', card: 'Kart / kimlik', electronics: 'Elektronik',
  bag: 'Çanta', clothing: 'Giysi', book: 'Kitap / defter', other: 'Diğer',
};
const MAX_PHOTO_BYTES = 5 * 1024 * 1024;

// ---------------------------------------------------------------------------
// Google Analytics 4
// ---------------------------------------------------------------------------
window.dataLayer = window.dataLayer || [];
function gtag() { window.dataLayer.push(arguments); }

function initAnalytics() {
  if (!cfg.gaMeasurementId) return;
  const s = document.createElement('script');
  s.async = true;
  s.src = `https://www.googletagmanager.com/gtag/js?id=${encodeURIComponent(cfg.gaMeasurementId)}`;
  document.head.appendChild(s);
  gtag('js', new Date());
  gtag('config', cfg.gaMeasurementId);
}

function track(eventName, params = {}) {
  if (cfg.gaMeasurementId) gtag('event', eventName, params);
}

// ---------------------------------------------------------------------------
// Authentication (Microsoft Entra ID)
// ---------------------------------------------------------------------------
const msalApp = new msal.PublicClientApplication({
  auth: {
    clientId: cfg.clientId,
    authority: `https://login.microsoftonline.com/${cfg.tenantId}`,
    redirectUri: `${window.location.origin}/`,
  },
  cache: { cacheLocation: 'sessionStorage' },
});
const loginRequest = { scopes: [cfg.apiScope] };

async function getToken() {
  const account = msalApp.getActiveAccount();
  try {
    const result = await msalApp.acquireTokenSilent({ ...loginRequest, account });
    return result.accessToken;
  } catch (err) {
    if (err instanceof msal.InteractionRequiredAuthError) {
      await msalApp.acquireTokenRedirect(loginRequest); // leaves the page
    }
    throw err;
  }
}

// ---------------------------------------------------------------------------
// API calls
// ---------------------------------------------------------------------------
async function api(path, options = {}) {
  const token = await getToken();
  const res = await fetch(`${cfg.apiBaseUrl}${path}`, {
    ...options,
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, ...(options.headers || {}) },
  });
  const body = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(body.error || `HTTP ${res.status}`);
  return body;
}

// ---------------------------------------------------------------------------
// Rendering
// ---------------------------------------------------------------------------
const escapeHtml = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => (
  { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]
));

function renderItems(items) {
  const me = msalApp.getActiveAccount()?.idTokenClaims?.oid;
  const box = $('#items');
  if (!items.length) {
    box.innerHTML = '<p class="muted">Henüz ilan yok. İlk ilanı sen ekle!</p>';
    return;
  }
  box.innerHTML = items.map((it) => {
    let photo = '<div class="photo">Fotoğraf yok</div>';
    if (it.photo?.status === 'ready' && it.photo.thumbnailUrl) {
      photo = `<div class="photo"><a href="${escapeHtml(it.photo.originalUrl)}" target="_blank" rel="noopener"><img src="${escapeHtml(it.photo.thumbnailUrl)}" alt="${escapeHtml(it.title)}"></a></div>`;
    } else if (it.photo?.status === 'processing') {
      photo = '<div class="photo">Fotoğraf işleniyor… (AWS Lambda)</div>';
    }
    const claimed = it.status === 'claimed';
    const canClaim = !claimed && it.reportedBy?.id !== me;
    return `
      <article class="item">
        ${photo}
        <div class="body">
          <div><span class="badge ${claimed ? 'claimed' : ''}">${claimed ? 'Sahibine ulaştı' : 'Sahibini bekliyor'}</span></div>
          <h3>${escapeHtml(it.title)}</h3>
          <div class="meta">${escapeHtml(CATEGORY_LABELS[it.category] || it.category)} · ${escapeHtml(it.location)}</div>
          ${it.description ? `<div class="meta">${escapeHtml(it.description)}</div>` : ''}
          <div class="meta">${escapeHtml(it.reportedBy?.name)} · ${new Date(it.createdAt).toLocaleString('tr-TR')}</div>
          ${claimed ? `<div class="meta">Sahiplenen: ${escapeHtml(it.claimedBy?.name)}</div>` : ''}
          ${canClaim ? `<button class="ghost" data-claim="${escapeHtml(it.id)}" data-category="${escapeHtml(it.category)}">Bu benim</button>` : ''}
        </div>
      </article>`;
  }).join('');
}

async function loadItems() {
  try {
    const items = await api('/items');
    renderItems(items);
    return items;
  } catch (err) {
    $('#items').innerHTML = `<p class="muted">İlanlar yüklenemedi: ${escapeHtml(err.message)}</p>`;
    return [];
  }
}

// After an upload the Lambda needs a few seconds; refresh until the photo is ready
async function waitForPhoto(itemId) {
  for (let i = 0; i < 10; i += 1) {
    await new Promise((r) => setTimeout(r, 3000));
    const items = await loadItems();
    if (items.find((it) => it.id === itemId)?.photo?.status === 'ready') return;
  }
}

// ---------------------------------------------------------------------------
// Report a found item
// ---------------------------------------------------------------------------
async function onSubmit(event) {
  event.preventDefault();
  const form = event.target;
  const status = $('#form-status');
  const button = $('#submit-btn');
  const file = form.photo.files[0];

  if (file && file.size > MAX_PHOTO_BYTES) {
    status.textContent = 'Fotoğraf 5 MB\'dan büyük olamaz.';
    return;
  }

  button.disabled = true;
  try {
    status.textContent = 'İlan kaydediliyor (Azure Functions → Cosmos DB)…';
    const { item, uploadUrl } = await api('/items', {
      method: 'POST',
      body: JSON.stringify({
        title: form.title.value,
        category: form.category.value,
        location: form.location.value,
        description: form.description.value,
        photoContentType: file ? file.type : null,
      }),
    });

    if (file && uploadUrl) {
      status.textContent = 'Fotoğraf yükleniyor (AWS S3, pre-signed URL)…';
      const put = await fetch(uploadUrl, { method: 'PUT', headers: { 'Content-Type': file.type }, body: file });
      if (!put.ok) throw new Error(`S3 upload failed (HTTP ${put.status})`);
    }

    // Custom GA4 event required by the assignment
    track('report_found_item', { item_category: item.category, has_photo: Boolean(file) });

    form.reset();
    status.textContent = file ? 'İlan yayınlandı. Küçük resim hazırlanıyor…' : 'İlan yayınlandı.';
    await loadItems();
    if (file) {
      await waitForPhoto(item.id);
      status.textContent = 'İlan yayınlandı.';
    }
  } catch (err) {
    status.textContent = `Hata: ${err.message}`;
  } finally {
    button.disabled = false;
  }
}

async function onClaim(event) {
  const button = event.target.closest('button[data-claim]');
  if (!button) return;
  button.disabled = true;
  try {
    await api(`/items/${encodeURIComponent(button.dataset.claim)}/claim`, { method: 'POST' });
    track('claim_item', { item_category: button.dataset.category });
    await loadItems();
  } catch (err) {
    alert(`Sahiplenilemedi: ${err.message}`);
    button.disabled = false;
  }
}

// ---------------------------------------------------------------------------
// Start
// ---------------------------------------------------------------------------
function showSignedIn(account) {
  $('#user-name').textContent = account.name || account.username;
  $('#login-btn').hidden = true;
  $('#logout-btn').hidden = false;
  $('#welcome').hidden = true;
  $('#app').hidden = false;
}

async function main() {
  initAnalytics();
  await msalApp.initialize();

  // Coming back from the Microsoft sign-in page?
  const result = await msalApp.handleRedirectPromise();
  if (result?.account) {
    msalApp.setActiveAccount(result.account);
    track('login', { method: 'Microsoft Entra ID' });
  }

  const account = msalApp.getActiveAccount() || msalApp.getAllAccounts()[0];
  $('#login-btn').addEventListener('click', () => msalApp.loginRedirect(loginRequest));
  $('#logout-btn').addEventListener('click', () => msalApp.logoutRedirect());

  if (!account) return;
  msalApp.setActiveAccount(account);
  showSignedIn(account);

  $('#item-form').addEventListener('submit', onSubmit);
  $('#items').addEventListener('click', onClaim);
  $('#refresh-btn').addEventListener('click', loadItems);
  await loadItems();
}

main().catch((err) => {
  console.error(err);
  document.querySelector('#welcome').insertAdjacentHTML('beforeend', `<p class="muted">Başlatılamadı: ${escapeHtml(err.message)}</p>`);
});
