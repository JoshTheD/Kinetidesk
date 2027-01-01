const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, X-Admin-Key, Range',
  'Access-Control-Expose-Headers': 'Content-Length, Content-Range, Accept-Ranges'
};

const ALLOWED_EXTS = {
  gif: { kind: 'gif', mime: 'image/gif' },
  mp4: { kind: 'video', mime: 'video/mp4' },
  mov: { kind: 'video', mime: 'video/quicktime' },
  m4v: { kind: 'video', mime: 'video/x-m4v' },
  webm: { kind: 'video', mime: 'video/webm' },
  png: { kind: 'image', mime: 'image/png' },
  jpg: { kind: 'image', mime: 'image/jpeg' },
  jpeg: { kind: 'image', mime: 'image/jpeg' },
  webp: { kind: 'image', mime: 'image/webp' },
  heic: { kind: 'image', mime: 'image/heic' }
};

function json(data, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', ...CORS_HEADERS, ...extraHeaders }
  });
}

function isAdmin(request, env) {
  const configured = (env.ADMIN_KEY || '').trim();
  const provided = (request.headers.get('X-Admin-Key') || '').trim();
  if (!configured || !provided) return false;
  if (configured.length !== provided.length) return false;
  let diff = 0;
  for (let i = 0; i < configured.length; i++) {
    diff |= configured.charCodeAt(i) ^ provided.charCodeAt(i);
  }
  return diff === 0;
}

function slugify(str) {
  return String(str || 'wallpaper')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 40) || 'wallpaper';
}

function parseJSONArray(raw, fallback = []) {
  try {
    const parsed = JSON.parse(raw || '[]');
    return Array.isArray(parsed) ? parsed : fallback;
  } catch {
    return fallback;
  }
}

function rowToItem(row, origin) {
  const isRemoteURL = /^https?:\/\//i.test(row.r2_key || '');
  return {
    id: row.id,
    title: row.title,
    author: row.author,
    description: row.description || null,
    kind: row.kind,
    url: isRemoteURL ? row.r2_key : `${origin}/api/media/${encodeURIComponent(row.r2_key)}`,
    thumbnailURL: null,
    tags: parseJSONArray(row.tags),
    width: row.width || null,
    height: row.height || null,
    frameCount: row.frame_count || null,
    fileSizeBytes: row.file_size_bytes || 0,
    dominantColors: parseJSONArray(row.dominant_colors),
    ageRating: row.age_rating === '18+' ? '18+' : 'everyone',
    status: row.status || 'approved',
    moderationReasons: parseJSONArray(row.moderation_reasons),
    dateAdded: row.date_added
  };
}

function parseRangeHeader(rangeHeader, totalSize) {
  if (!rangeHeader || !rangeHeader.startsWith('bytes=')) return null;
  const spec = rangeHeader.replace('bytes=', '').split(',')[0].trim();
  const [startStr, endStr] = spec.split('-');
  let start = startStr === '' ? null : Number(startStr);
  let end = endStr === '' ? null : Number(endStr);
  if (start === null && end === null) return null;
  if (start === null) {
    start = Math.max(0, totalSize - end);
    end = totalSize - 1;
  } else if (end === null || end >= totalSize) {
    end = totalSize - 1;
  }
  if (!Number.isFinite(start) || !Number.isFinite(end) || start > end || start < 0) return null;
  return { offset: start, length: end - start + 1, start, end };
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const origin = url.origin;
    const method = request.method;

    if (method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    try {
      // Health check
      if (url.pathname === '/api/health' && method === 'GET') {
        return json({
          ok: true,
          service: 'kinetidesk-community',
          maxUploadMB: Number(env.MAX_UPLOAD_MB || 100)
        });
      }

      // Public catalog of approved wallpapers
      if (url.pathname === '/api/catalog' && method === 'GET') {
        const res = await env.DB.prepare(
          `SELECT * FROM wallpapers WHERE status = 'approved' ORDER BY date_added DESC LIMIT 500`
        ).all();
        const items = (res.results || []).map(r => rowToItem(r, origin));
        const updatedAt = items.length ? items[0].dateAdded : new Date().toISOString();
        return json({ version: 2, updatedAt, items }, 200, {
          'Cache-Control': 'public, max-age=15'
        });
      }

      // Direct file upload (multipart/form-data) — no GitHub needed, supports up to MAX_UPLOAD_MB
      if (url.pathname === '/api/upload' && method === 'POST') {
        const maxMB = Math.max(10, Number(env.MAX_UPLOAD_MB || 100));
        const maxBytes = maxMB * 1024 * 1024;
        const contentType = request.headers.get('content-type') || '';
        if (!contentType.includes('multipart/form-data')) {
          return json({ ok: false, error: 'Expected multipart/form-data upload.' }, 400);
        }

        const form = await request.formData();
        const file = form.get('file');
        const directURL = String(form.get('directURL') || '').trim();
        const title = String(form.get('title') || '').trim().slice(0, 80) || 'Community Wallpaper';
        const author = String(form.get('author') || '').trim().slice(0, 50) || 'Community';
        const description = String(form.get('description') || '').trim().slice(0, 500) || null;
        const rawTags = String(form.get('tags') || 'community');
        const tags = Array.from(new Set(rawTags.split(',').map(t => t.trim().toLowerCase()).filter(Boolean))).slice(0, 12);
        const requestedRating = String(form.get('ageRating') || 'everyone') === '18+' ? '18+' : 'everyone';
        const pendingFlag = String(form.get('requestApproval') || '') === '1';
        const reasons = parseJSONArray(String(form.get('safetyReasons') || '[]')).map(String).slice(0, 8);
        const dominantColors = parseJSONArray(String(form.get('dominantColors') || '[]'))
          .filter(c => typeof c === 'string' && /^#[0-9a-fA-F]{6}$/.test(c))
          .map(c => c.toUpperCase())
          .slice(0, 5);
        const width = Number(form.get('width')) || null;
        const height = Number(form.get('height')) || null;
        const frameCount = Number(form.get('frameCount')) || null;

        if (requestedRating === '18+' && !tags.includes('18+')) tags.push('18+');

        const id = `${slugify(title)}-${crypto.randomUUID().slice(0, 8)}`;
        const now = new Date().toISOString();
        let ext = 'gif';
        let kind = 'gif';
        let r2Key = '';
        let fileSizeBytes = 0;

        if (file && typeof file === 'object' && typeof file.stream === 'function' && file.size > 0) {
          if (file.size > maxBytes) {
            return json({ ok: false, error: `File exceeds ${maxMB} MB upload limit.` }, 413);
          }
          const nameParts = String(file.name || '').toLowerCase().split('.');
          const rawExt = nameParts.length > 1 ? nameParts.pop() : '';
          const meta = ALLOWED_EXTS[rawExt];
          if (!meta) {
            return json({ ok: false, error: `Unsupported file type ".${rawExt}". Supported: ${Object.keys(ALLOWED_EXTS).join(', ')}` }, 400);
          }
          ext = rawExt;
          kind = meta.kind;
          fileSizeBytes = file.size;
          r2Key = `${id}.${ext}`;
          await env.MEDIA.put(r2Key, file.stream(), {
            httpMetadata: {
              contentType: meta.mime,
              cacheControl: 'public, max-age=31536000, immutable'
            }
          });
        } else if (directURL && /^https?:\/\//i.test(directURL)) {
          const urlPath = directURL.split('?')[0];
          const urlExt = (urlPath.split('.').pop() || '').toLowerCase();
          const meta = ALLOWED_EXTS[urlExt] || ALLOWED_EXTS.gif;
          ext = ALLOWED_EXTS[urlExt] ? urlExt : 'gif';
          kind = meta.kind;
          r2Key = directURL;
        } else {
          return json({ ok: false, error: 'Attach a media file or provide a valid https:// URL.' }, 400);
        }

        // Clean uploads publish immediately; flagged/requested-approval items go to the in-app Admin Approval queue
        const status = pendingFlag ? 'pending' : 'approved';

        await env.DB.prepare(
          `INSERT INTO wallpapers (id, title, author, description, kind, ext, r2_key, tags, width, height, frame_count, file_size_bytes, dominant_colors, age_rating, status, moderation_reasons, date_added)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
        ).bind(
          id, title, author, description, kind, ext, r2Key,
          JSON.stringify(tags), width, height, frameCount, fileSizeBytes,
          JSON.stringify(dominantColors), requestedRating, status,
          JSON.stringify(reasons), now
        ).run();

        const created = rowToItem({
          id, title, author, description, kind, ext, r2_key: r2Key,
          tags: JSON.stringify(tags), width, height, frame_count: frameCount,
          file_size_bytes: fileSizeBytes, dominant_colors: JSON.stringify(dominantColors),
          age_rating: requestedRating, status, moderation_reasons: JSON.stringify(reasons),
          date_added: now
        }, origin);

        return json({ ok: true, status, item: created }, 201);
      }

      // Stream media from R2 with Range support (smooth looping for MP4/MOV/WebM!)
      if (url.pathname.startsWith('/api/media/') && (method === 'GET' || method === 'HEAD')) {
        const key = decodeURIComponent(url.pathname.slice('/api/media/'.length));
        if (!key || key.includes('..') || key.includes('/')) {
          return json({ ok: false, error: 'Invalid media key' }, 400);
        }
        const rangeHeader = request.headers.get('Range');
        if (rangeHeader) {
          const head = await env.MEDIA.head(key);
          if (!head) return new Response('Not found', { status: 404, headers: CORS_HEADERS });
          const parsed = parseRangeHeader(rangeHeader, head.size);
          if (!parsed) {
            return new Response('Range Not Satisfiable', {
              status: 416,
              headers: { ...CORS_HEADERS, 'Content-Range': `bytes */${head.size}` }
            });
          }
          const obj = await env.MEDIA.get(key, { range: { offset: parsed.offset, length: parsed.length } });
          if (!obj) return new Response('Not found', { status: 404, headers: CORS_HEADERS });
          const headers = new Headers(CORS_HEADERS);
          obj.writeHttpMetadata(headers);
          headers.set('Accept-Ranges', 'bytes');
          headers.set('Content-Range', `bytes ${parsed.start}-${parsed.end}/${head.size}`);
          headers.set('Content-Length', String(parsed.length));
          headers.set('Cache-Control', 'public, max-age=31536000, immutable');
          return new Response(method === 'HEAD' ? null : obj.body, { status: 206, headers });
        }

        const obj = await env.MEDIA.get(key);
        if (!obj) return new Response('Not found', { status: 404, headers: CORS_HEADERS });
        const headers = new Headers(CORS_HEADERS);
        obj.writeHttpMetadata(headers);
        headers.set('Accept-Ranges', 'bytes');
        headers.set('Content-Length', String(obj.size));
        headers.set('Cache-Control', 'public, max-age=31536000, immutable');
        return new Response(method === 'HEAD' ? null : obj.body, { status: 200, headers });
      }

      // Admin: list pending approval queue
      if (url.pathname === '/api/admin/pending' && method === 'GET') {
        if (!isAdmin(request, env)) return json({ ok: false, error: 'Invalid admin key.' }, 401);
        const res = await env.DB.prepare(
          `SELECT * FROM wallpapers WHERE status = 'pending' ORDER BY date_added ASC`
        ).all();
        return json({ ok: true, items: (res.results || []).map(r => rowToItem(r, origin)) });
      }

      // Admin: approve, approve as 18+, or reject & delete
      if (url.pathname === '/api/admin/moderate' && method === 'POST') {
        if (!isAdmin(request, env)) return json({ ok: false, error: 'Invalid admin key.' }, 401);
        const body = await request.json().catch(() => ({}));
        const id = String(body.id || '').trim();
        const action = String(body.action || '').trim();
        if (!id || !['approve', 'approve18', 'reject'].includes(action)) {
          return json({ ok: false, error: 'Provide id and action (approve | approve18 | reject).' }, 400);
        }
        const existing = await env.DB.prepare(`SELECT * FROM wallpapers WHERE id = ?`).bind(id).first();
        if (!existing) return json({ ok: false, error: 'Item not found.' }, 404);

        if (action === 'reject') {
          if (existing.r2_key && !/^https?:\/\//i.test(existing.r2_key)) {
            await env.MEDIA.delete(existing.r2_key);
          }
          await env.DB.prepare(`DELETE FROM wallpapers WHERE id = ?`).bind(id).run();
          return json({ ok: true, id, status: 'rejected' });
        }

        const nextRating = action === 'approve18' ? '18+' : 'everyone';
        const tags = parseJSONArray(existing.tags);
        if (nextRating === '18+' && !tags.includes('18+')) tags.push('18+');

        await env.DB.prepare(
          `UPDATE wallpapers SET status = 'approved', age_rating = ?, tags = ? WHERE id = ?`
        ).bind(nextRating, JSON.stringify(tags), id).run();

        return json({ ok: true, id, status: 'approved', ageRating: nextRating });
      }

      // Admin: delete any live wallpaper
      if (url.pathname.startsWith('/api/admin/item/') && method === 'DELETE') {
        if (!isAdmin(request, env)) return json({ ok: false, error: 'Invalid admin key.' }, 401);
        const id = decodeURIComponent(url.pathname.slice('/api/admin/item/'.length));
        const existing = await env.DB.prepare(`SELECT * FROM wallpapers WHERE id = ?`).bind(id).first();
        if (!existing) return json({ ok: false, error: 'Item not found.' }, 404);
        if (existing.r2_key && !/^https?:\/\//i.test(existing.r2_key)) {
          await env.MEDIA.delete(existing.r2_key);
        }
        await env.DB.prepare(`DELETE FROM wallpapers WHERE id = ?`).bind(id).run();
        return json({ ok: true, id, deleted: true });
      }

      return json({ ok: false, error: 'Not found' }, 404);
    } catch (err) {
      return json({ ok: false, error: err?.message || 'Internal server error' }, 500);
    }
  }
};
