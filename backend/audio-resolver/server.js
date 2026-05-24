import http from 'node:http';
import { execFile } from 'node:child_process';
import { existsSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { URL } from 'node:url';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import Database from 'better-sqlite3';

const appDir = dirname(fileURLToPath(import.meta.url));
const portValue = process.env.PORT || '8787';
const listenTarget = /^\d+$/.test(portValue) ? Number(portValue) : portValue;
const cacheTtlMs = Number.parseInt(process.env.CACHE_TTL_MS || '21600000', 10);
const refreshIntervalMs = Number.parseInt(
  process.env.CACHE_REFRESH_INTERVAL_MS || '3600000',
  10,
);
const refreshMaxItems = Number.parseInt(
  process.env.CACHE_REFRESH_MAX_ITEMS || '50',
  10,
);
const refreshRecentWindowMs = Number.parseInt(
  process.env.CACHE_REFRESH_RECENT_WINDOW_MS || '86400000',
  10,
);
const requestTimeoutMs = Number.parseInt(
  process.env.REQUEST_TIMEOUT_MS || '7000',
  10,
);
const ytDlpTimeoutMs = Number.parseInt(
  process.env.YT_DLP_TIMEOUT_MS || `${Math.max(requestTimeoutMs, 12000)}`,
  10,
);
const execFileAsync = promisify(execFile);
const localYtDlpPath = join(appDir, 'bin', 'yt-dlp.exe');
const ytDlpPath =
  process.env.YT_DLP_PATH || (existsSync(localYtDlpPath) ? localYtDlpPath : '');
const cacheDbPath =
  process.env.CACHE_DB_PATH || join(appDir, 'data', 'cache.sqlite');

const pipedInstances = (
  process.env.PIPED_INSTANCES ||
  'https://pipedapi.kavin.rocks,https://pipedapi.phoenix-inter.net,https://api.piped.yt,https://pipedapi.adminforge.de,https://pipedapi.syncpundit.io,https://pipedapi-libre.kavin.rocks'
)
  .split(',')
  .map((item) => item.trim())
  .filter(Boolean);

const invidiousInstances = (
  process.env.INVIDIOUS_INSTANCES ||
  'https://yewtu.be,https://inv.nadeko.net,https://inv.tux.pizza,https://iv.datura.network'
)
  .split(',')
  .map((item) => item.trim())
  .filter(Boolean);

const resolveInflight = new Map();
mkdirSync(dirname(cacheDbPath), {recursive: true});
const cacheDb = new Database(cacheDbPath);
cacheDb.pragma('journal_mode = WAL');
cacheDb.pragma('busy_timeout = 5000');
cacheDb.exec(`
  CREATE TABLE IF NOT EXISTS audio_cache (
    video_id TEXT PRIMARY KEY,
    direct_url TEXT NOT NULL,
    format TEXT NOT NULL DEFAULT '',
    codec TEXT NOT NULL DEFAULT '',
    bitrate INTEGER NOT NULL DEFAULT 0,
    source TEXT NOT NULL DEFAULT '',
    resolved_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    last_used_at INTEGER NOT NULL,
    play_count INTEGER NOT NULL DEFAULT 0,
    refresh_error TEXT NOT NULL DEFAULT '',
    refresh_error_at INTEGER NOT NULL DEFAULT 0
  );
  CREATE INDEX IF NOT EXISTS idx_audio_cache_expires_at ON audio_cache(expires_at);
  CREATE INDEX IF NOT EXISTS idx_audio_cache_last_used_at ON audio_cache(last_used_at);
`);

const cacheStatements = {
  getValid: cacheDb.prepare(`
    SELECT * FROM audio_cache
    WHERE video_id = ? AND expires_at > ?
  `),
  getAny: cacheDb.prepare('SELECT * FROM audio_cache WHERE video_id = ?'),
  upsert: cacheDb.prepare(`
    INSERT INTO audio_cache (
      video_id, direct_url, format, codec, bitrate, source, resolved_at,
      expires_at, last_used_at, play_count, refresh_error, refresh_error_at
    ) VALUES (
      @videoId, @directUrl, @format, @codec, @bitrate, @source, @resolvedAt,
      @expiresAt, @lastUsedAt, COALESCE(@playCount, 0), '', 0
    )
    ON CONFLICT(video_id) DO UPDATE SET
      direct_url = excluded.direct_url,
      format = excluded.format,
      codec = excluded.codec,
      bitrate = excluded.bitrate,
      source = excluded.source,
      resolved_at = excluded.resolved_at,
      expires_at = excluded.expires_at,
      last_used_at = excluded.last_used_at,
      play_count = audio_cache.play_count,
      refresh_error = '',
      refresh_error_at = 0
  `),
  touch: cacheDb.prepare(`
    UPDATE audio_cache
    SET last_used_at = ?, play_count = play_count + 1
    WHERE video_id = ?
  `),
  delete: cacheDb.prepare('DELETE FROM audio_cache WHERE video_id = ?'),
  countValid: cacheDb.prepare(
    'SELECT COUNT(*) AS count FROM audio_cache WHERE expires_at > ?',
  ),
  countTotal: cacheDb.prepare('SELECT COUNT(*) AS count FROM audio_cache'),
  refreshCandidates: cacheDb.prepare(`
    SELECT video_id
    FROM audio_cache
    WHERE last_used_at >= ?
    ORDER BY expires_at ASC, last_used_at DESC
    LIMIT ?
  `),
  markRefreshError: cacheDb.prepare(`
    UPDATE audio_cache
    SET refresh_error = ?, refresh_error_at = ?
    WHERE video_id = ?
  `),
};

function json(res, status, body) {
  if (res.headersSent || res.writableEnded) {
    return;
  }

  const payload = JSON.stringify(body);
  res.writeHead(status, {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers':
      'Accept, Authorization, Content-Type, Origin, Range, User-Agent',
    'Access-Control-Allow-Methods': 'GET, OPTIONS',
    'Cache-Control': 'no-store',
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(payload),
  });
  res.end(payload);
}

function boolEnv(name, fallback = false) {
  const value = String(process.env[name] || '').trim().toLowerCase(); // Env oku
  if (!value) return fallback; // Bos ise varsayilan
  return value === '1' || value === 'true' || value === 'yes' || value === 'evet'; // Bool metni
}

function intEnv(name, fallback = 0) {
  const value = Number.parseInt(process.env[name] || '', 10); // Env sayi oku
  return Number.isFinite(value) ? value : fallback; // Gecersizse varsayilan
}

function appUpdateManifest() {
  const apkUrl = String(process.env.APP_UPDATE_APK_URL || '').trim(); // APK URL
  return {
    enabled: boolEnv('APP_UPDATE_ENABLED', Boolean(apkUrl)), // Kontrol aktif mi
    versionCode: intEnv('APP_UPDATE_VERSION_CODE', 1), // Yeni build numarasi
    versionName: process.env.APP_UPDATE_VERSION_NAME || '1.0.0', // Surum etiketi
    minimumSupportedVersionCode: intEnv('APP_UPDATE_MIN_SUPPORTED_VERSION_CODE', 0), // Zorunlu alt sinir
    apkUrl, // APK indirme linki
    apkSizeBytes: intEnv('APP_UPDATE_APK_SIZE_BYTES', 0), // Boyut kontrolu
    sha256: String(process.env.APP_UPDATE_SHA256 || '').trim(), // Hash kontrolu
    releaseNotes: process.env.APP_UPDATE_RELEASE_NOTES || '', // Diyalog notu
    mandatory: boolEnv('APP_UPDATE_MANDATORY'), // Kapatilamaz mi
  }; // Uygulamanin bekledigi manifest
}

function cleanVideoId(raw) {
  const value = String(raw || '').trim();
  return /^[a-zA-Z0-9_-]{6,32}$/.test(value) ? value : '';
}

function cleanSearchQuery(raw) {
  return String(raw || '').replace(/\s+/g, ' ').trim().slice(0, 160);
}

function cleanLimit(raw, fallback = 20) {
  const value = Number.parseInt(String(raw || ''), 10);
  if (!Number.isFinite(value)) return fallback;
  return Math.max(1, Math.min(40, value));
}

async function fetchWithTimeout(url, options = {}) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), requestTimeoutMs);
  try {
    return await fetch(url, {...options, signal: controller.signal});
  } finally {
    clearTimeout(timer);
  }
}

function normalizeTrack(item) {
  const id =
    item?.id ||
    item?.videoId ||
    item?.url?.match?.(/(?:v=|\/watch\?v=|youtu\.be\/)([a-zA-Z0-9_-]{6,32})/)?.[1] ||
    '';
  const videoId = cleanVideoId(id);
  if (!videoId) return null;
  const title = String(item.title || item.name || '').trim();
  if (!title) return null;
  const author = String(
    item.author ||
      item.uploader ||
      item.channel ||
      item.uploaderName ||
      item.channelName ||
      'YouTube',
  ).trim();
  const durationSeconds = Number(
    item.duration ||
      item.durationSeconds ||
      item.lengthSeconds ||
      item.durationInSeconds ||
      0,
  );
  const thumb =
    item.thumbnail ||
    item.thumbnailUrl ||
    item.bestThumbnail?.url ||
    item.thumbnails?.[0]?.url ||
    '';
  return {
    id: videoId,
    title,
    author: author || 'YouTube',
    durationMs: Number.isFinite(durationSeconds) && durationSeconds > 0
      ? Math.round(durationSeconds * 1000)
      : null,
    channelId: item.channelId || item.uploaderId || null,
    isLive: Boolean(item.isLive || item.live),
    source: 'youtube',
    artworkUrl: thumb || `https://img.youtube.com/vi/${videoId}/hqdefault.jpg`,
    webpageUrl: `https://www.youtube.com/watch?v=${videoId}`,
  };
}

async function searchWithYtDlp(query, limit) {
  if (!ytDlpPath) {
    throw new Error('yt-dlp yok');
  }
  const {stdout} = await execFileAsync(
    ytDlpPath,
    [
      '--dump-json',
      '--flat-playlist',
      '--no-warnings',
      `ytsearch${limit}:${query}`,
    ],
    {
      timeout: ytDlpTimeoutMs,
      maxBuffer: 4 * 1024 * 1024,
      windowsHide: true,
    },
  );
  return stdout
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter(Boolean)
    .map((line) => {
      try {
        return normalizeTrack(JSON.parse(line));
      } catch {
        return null;
      }
    })
    .filter(Boolean)
    .slice(0, limit);
}

async function searchWithInvidious(query, limit) {
  let lastError;
  for (const instance of invidiousInstances) {
    try {
      const url = new URL('/api/v1/search', instance);
      url.searchParams.set('q', query);
      url.searchParams.set('type', 'video');
      url.searchParams.set('sort_by', 'relevance');
      const response = await fetchWithTimeout(url, {
        headers: {'User-Agent': 'MusicalyResolver/1.0'},
      });
      if (!response.ok) {
        throw new Error(`${instance} search ${response.status}`);
      }
      const body = await response.json();
      const tracks = (Array.isArray(body) ? body : [])
        .map(normalizeTrack)
        .filter(Boolean)
        .slice(0, limit);
      if (tracks.length) return tracks;
    } catch (error) {
      lastError = error;
      console.warn(`Search failed via ${instance}: ${describeError(error)}`);
    }
  }
  throw lastError || new Error('Arama sonucu bulunamadi');
}

async function searchTracks(query, limit) {
  try {
    const tracks = await searchWithYtDlp(query, limit);
    if (tracks.length) return tracks;
  } catch (error) {
    console.warn(`Search failed via yt-dlp: ${describeError(error)}`);
  }
  return searchWithInvidious(query, limit);
}

function delay(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function describeError(error) {
  const message = error instanceof Error ? error.message : String(error);
  const stderr =
    error && typeof error === 'object' && 'stderr' in error
      ? String(error.stderr || '').trim()
      : '';
  return stderr ? `${message}: ${stderr}` : message;
}

function cacheRowToValue(row) {
  return {
    videoId: row.video_id,
    directUrl: row.direct_url,
    format: row.format || '',
    codec: row.codec || '',
    bitrate: Number(row.bitrate || 0),
    source: row.source || 'sqlite',
    resolvedAt: Number(row.resolved_at || 0),
  };
}

function readCachedAudio(videoId) {
  const row = cacheStatements.getValid.get(videoId, Date.now());
  if (!row) {
    return null;
  }

  cacheStatements.touch.run(Date.now(), videoId);
  return cacheRowToValue(row);
}

function hasValidCachedAudio(videoId) {
  return Boolean(cacheStatements.getValid.get(videoId, Date.now()));
}

function writeCachedAudio(value, options = {}) {
  const now = Date.now();
  cacheStatements.upsert.run({
    videoId: value.videoId,
    directUrl: value.directUrl,
    format: value.format || '',
    codec: value.codec || '',
    bitrate: Number(value.bitrate || 0),
    source: value.source || '',
    resolvedAt: Number(value.resolvedAt || now),
    expiresAt: now + cacheTtlMs,
    lastUsedAt: Number(options.lastUsedAt || now),
    playCount: 0,
  });
}

function deleteCachedAudio(videoId) {
  cacheStatements.delete.run(videoId);
}

function cacheStats() {
  const now = Date.now();
  return {
    cacheSize: Number(cacheStatements.countValid.get(now).count || 0),
    cacheTotal: Number(cacheStatements.countTotal.get().count || 0),
    cacheTtlMs,
    refreshIntervalMs,
    refreshMaxItems,
  };
}

async function resolveAudio(videoId, options = {}) {
  const existingRow = options.forceRefresh
    ? cacheStatements.getAny.get(videoId)
    : null;

  if (!options.forceRefresh) {
    const cached = readCachedAudio(videoId);
    if (cached) {
      return cached;
    }
  }

  const inflightKey = options.forceRefresh ? `${videoId}:refresh` : videoId;
  const inflight = resolveInflight.get(inflightKey);
  if (inflight) {
    return inflight;
  }

  const request = resolveAudioFromSources(videoId)
    .then((value) => {
      writeCachedAudio(value, {
        lastUsedAt: existingRow?.last_used_at,
      });
      return value;
    })
    .finally(() => {
      resolveInflight.delete(inflightKey);
    });
  resolveInflight.set(inflightKey, request);
  return request;
}

let refreshRunning = false;

async function refreshCachedAudio() {
  if (refreshRunning) {
    return;
  }

  refreshRunning = true;
  const startedAt = Date.now();
  const minLastUsedAt = startedAt - refreshRecentWindowMs;
  const candidates = cacheStatements.refreshCandidates.all(
    minLastUsedAt,
    refreshMaxItems,
  );

  let refreshed = 0;
  let failed = 0;
  try {
    for (const candidate of candidates) {
      const videoId = candidate.video_id;
      try {
        await resolveAudio(videoId, {forceRefresh: true});
        refreshed += 1;
        await delay(500);
      } catch (error) {
        failed += 1;
        cacheStatements.markRefreshError.run(
          describeError(error).slice(0, 500),
          Date.now(),
          videoId,
        );
        console.warn(
          `Cache refresh failed for ${videoId}: ${describeError(error)}`,
        );
      }
    }
  } finally {
    refreshRunning = false;
    if (candidates.length > 0) {
      console.log(
        `Cache refresh finished: ${refreshed} refreshed, ${failed} failed`,
      );
    }
  }
}

function startCacheRefreshJob() {
  if (refreshIntervalMs <= 0 || refreshMaxItems <= 0) {
    console.log('Cache refresh job disabled');
    return;
  }

  setInterval(() => {
    refreshCachedAudio().catch((error) => {
      console.warn(`Cache refresh job failed: ${describeError(error)}`);
    });
  }, refreshIntervalMs).unref();
}

async function resolveAudioFromSources(videoId) {
  let lastError = null;

  if (ytDlpPath) {
    for (let attempt = 1; attempt <= 2; attempt++) {
      try {
        const value = await resolveWithYtDlp(videoId);
        return value;
      } catch (error) {
        lastError = error;
        console.warn(
          `Resolve failed via yt-dlp attempt ${attempt}: ${describeError(
            error,
          )}`,
        );
        if (attempt === 1) {
          await delay(350);
        }
      }
    }
  }

  for (const instance of pipedInstances) {
    try {
      const response = await fetchWithTimeout(`${instance}/streams/${videoId}`, {
        headers: {
          Accept: 'application/json',
          'User-Agent': 'MusicalyResolver/1.0',
        },
      });

      if (!response.ok) {
        throw new Error(`${instance} HTTP ${response.status}`);
      }

      const body = await response.json();
      const stream = pickBestAudioStream(body.audioStreams || []);
      if (!stream?.url) {
        throw new Error(`${instance} audio stream yok`);
      }

      const value = {
        videoId,
        directUrl: stream.url,
        format: stream.format || '',
        codec: stream.codec || '',
        bitrate: Number(stream.bitrate || 0),
        source: instance,
        resolvedAt: Date.now(),
      };
      return value;
    } catch (error) {
      lastError = error;
      console.warn(
        `Resolve failed via ${instance}: ${describeError(error)}`,
      );
    }
  }

  for (const instance of invidiousInstances) {
    try {
      const response = await fetchWithTimeout(
        `${instance}/api/v1/videos/${videoId}`,
        {
          headers: {
            Accept: 'application/json',
            'User-Agent': 'MusicalyResolver/1.0',
          },
        },
      );

      if (!response.ok) {
        throw new Error(`${instance} HTTP ${response.status}`);
      }

      const body = await response.json();
      const stream = pickBestInvidiousAudioStream(
        body.adaptiveFormats || body.formatStreams || [],
      );
      if (!stream?.url) {
        throw new Error(`${instance} audio stream yok`);
      }

      const value = {
        videoId,
        directUrl: stream.url,
        format: stream.container || stream.type || '',
        codec: stream.encoding || stream.encodingType || '',
        bitrate: Number(stream.bitrate || 0),
        source: instance,
        resolvedAt: Date.now(),
      };
      return value;
    } catch (error) {
      lastError = error;
      console.warn(
        `Resolve failed via ${instance}: ${describeError(error)}`,
      );
    }
  }

  throw lastError || new Error('Audio stream cozulmedi');
}

async function resolveWithYtDlp(videoId) {
  const videoUrl = `https://www.youtube.com/watch?v=${videoId}`;
  const {stdout} = await execFileAsync(
    ytDlpPath,
    [
      '--no-playlist',
      '--no-warnings',
      '--skip-download',
      '--get-url',
      '-f',
      'bestaudio[ext=m4a]/bestaudio[acodec=opus]/bestaudio',
      videoUrl,
    ],
    {timeout: ytDlpTimeoutMs, windowsHide: true},
  );

  const directUrl = stdout
    .split(/\r?\n/)
    .map((line) => line.trim())
    .find((line) => line.startsWith('http'));

  if (!directUrl) {
    throw new Error('yt-dlp direkt ses URL dondurmedi');
  }

  return {
    videoId,
    directUrl,
    format: 'yt-dlp',
    codec: 'bestaudio',
    bitrate: 0,
    source: 'yt-dlp',
    resolvedAt: Date.now(),
  };
}

function pickBestAudioStream(streams) {
  return streams
    .filter((stream) => stream && stream.url)
    .filter(isOptimizedAudioStream)
    .sort((a, b) => streamScore(b) - streamScore(a))[0];
}

function pickBestInvidiousAudioStream(streams) {
  return streams
    .filter((stream) => stream && stream.url)
    .filter((stream) => {
      const type = String(stream.type || '').toLowerCase();
      const encoding = String(stream.encoding || '').toLowerCase();
      return type.includes('audio/') || encoding.includes('opus');
    })
    .sort((a, b) => invidiousStreamScore(b) - invidiousStreamScore(a))[0];
}

function invidiousStreamScore(stream) {
  const type = String(stream.type || '').toLowerCase();
  const encoding = String(stream.encoding || '').toLowerCase();
  let score = Number(stream.bitrate || 0);

  if (encoding.includes('opus')) score += 40;
  if (type.includes('audio/mp4')) score += 25;
  if (Number(stream.clen || 0) > 0) score += 5;
  return score;
}

function isOptimizedAudioStream(stream) {
  const format = String(stream.format || '').toLowerCase();
  const codec = String(stream.codec || '').toLowerCase();
  const mimeType = String(stream.mimeType || '').toLowerCase();

  return (
    format.includes('m4a') ||
    format.includes('mp4') ||
    codec.includes('opus') ||
    mimeType.includes('audio/mp4') ||
    mimeType.includes('audio/webm')
  );
}

function streamScore(stream) {
  const format = String(stream.format || '').toLowerCase();
  const codec = String(stream.codec || '').toLowerCase();
  let score = Number(stream.bitrate || 0);

  if (codec.includes('opus')) score += 40;
  if (format.includes('m4a') || format.includes('mp4')) score += 25;
  if (Number(stream.contentLength || 0) > 0) score += 5;
  return score;
}

function proxyHeaders(req) {
  const headers = {
    'User-Agent':
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0 Mobile Safari/537.36',
    Accept: '*/*',
    Referer: 'https://www.youtube.com/',
    Origin: 'https://www.youtube.com',
    Connection: 'keep-alive',
  };

  if (req.headers.range) {
    headers.Range = req.headers.range;
  }

  return headers;
}

function requestOrigin(req) {
  const forwardedProto = String(req.headers['x-forwarded-proto'] || '')
    .split(',')[0]
    .trim();
  const host = String(req.headers.host || '');
  const hostLower = host.toLowerCase();
  const proto =
    forwardedProto ||
    (hostLower.includes('localhost') ||
    hostLower.startsWith('127.') ||
    hostLower.startsWith('[::1]')
      ? 'http'
      : 'https');
  return `${proto}://${host}`;
}

async function handleResolve(req, res, videoId) {
  const hadCachedValue = hasValidCachedAudio(videoId);
  const resolved = await resolveAudio(videoId);
  const origin = requestOrigin(req);
  json(res, 200, {
    videoId,
    url: `${origin}/stream/${videoId}`,
    directUrl: resolved.directUrl,
    format: resolved.format,
    codec: resolved.codec,
    bitrate: resolved.bitrate,
    source: resolved.source,
    cache: hadCachedValue ? 'sqlite-hit' : 'sqlite',
  });
}

async function handleStream(req, res, videoId) {
  let resolved = await resolveAudio(videoId);
  let upstream = await fetchWithTimeout(resolved.directUrl, {
    headers: proxyHeaders(req),
  });

  if (!upstream.ok && upstream.status !== 206) {
    deleteCachedAudio(videoId);
    console.warn(
      `Upstream stream failed for ${videoId} with ${upstream.status}; refreshing cache`,
    );
    resolved = await resolveAudio(videoId, {forceRefresh: true});
    upstream = await fetchWithTimeout(resolved.directUrl, {
      headers: proxyHeaders(req),
    });

    if (!upstream.ok && upstream.status !== 206) {
      deleteCachedAudio(videoId);
      json(res, 502, {
        error: 'Upstream stream hatasi',
        status: upstream.status,
      });
      return;
    }
  }

  const headers = {
    'Access-Control-Allow-Origin': '*',
    'Accept-Ranges': upstream.headers.get('accept-ranges') || 'bytes',
    'Cache-Control': 'public, max-age=300',
    'Content-Type':
      upstream.headers.get('content-type') || 'application/octet-stream',
  };

  for (const name of ['content-length', 'content-range']) {
    const value = upstream.headers.get(name);
    if (value) headers[name] = value;
  }

  res.writeHead(upstream.status, headers);
  if (upstream.body) {
    await upstream.body.pipeTo(
      new WritableStream({
        write(chunk) {
          res.write(Buffer.from(chunk));
        },
        close() {
          res.end();
        },
        abort(error) {
          res.destroy(error);
        },
      }),
    );
  } else {
    res.end();
  }
}

async function handleSearch(req, res, url) {
  const query = cleanSearchQuery(url.searchParams.get('q'));
  const limit = cleanLimit(url.searchParams.get('limit'), 20);
  if (!query) {
    json(res, 400, {error: 'Arama sorgusu gerekli'});
    return;
  }
  const tracks = await searchTracks(query, limit);
  json(res, 200, {query, tracks});
}

const server = http.createServer(async (req, res) => {
  try {
    if (req.method === 'OPTIONS') {
      res.writeHead(204, {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Headers':
          'Accept, Authorization, Content-Type, Origin, Range, User-Agent',
        'Access-Control-Allow-Methods': 'GET, OPTIONS',
      });
      res.end();
      return;
    }

    const url = new URL(req.url || '/', `http://${req.headers.host}`);
    const parts = url.pathname.split('/').filter(Boolean);

    if (req.method === 'GET' && url.pathname === '/health') {
      json(res, 200, {
        ok: true,
        cache: 'sqlite',
        ...cacheStats(),
      });
      return;
    }

    if (req.method === 'GET' && url.pathname === '/app-update') {
      json(res, 200, appUpdateManifest()); // APK update manifesti
      return;
    }

    if (req.method === 'GET' && parts.length === 1 && parts[0] === 'search') {
      await handleSearch(req, res, url);
      return;
    }

    if (req.method === 'GET' && parts.length === 2 && parts[0] === 'resolve') {
      const videoId = cleanVideoId(parts[1]);
      if (!videoId) return json(res, 400, {error: 'Gecersiz videoId'});
      await handleResolve(req, res, videoId);
      return;
    }

    if (req.method === 'GET' && parts.length === 2 && parts[0] === 'stream') {
      const videoId = cleanVideoId(parts[1]);
      if (!videoId) return json(res, 400, {error: 'Gecersiz videoId'});
      await handleStream(req, res, videoId);
      return;
    }

    json(res, 404, {error: 'Bulunamadi'});
  } catch (error) {
    console.error(error);
    if (res.headersSent || res.writableEnded) {
      if (!res.writableEnded) {
        res.destroy(error instanceof Error ? error : undefined);
      }
      return;
    }

    json(res, 500, {
      error: error instanceof Error ? error.message : String(error),
    });
  }
});

if (typeof listenTarget === 'number') {
  server.listen(listenTarget, '0.0.0.0', () => {
    console.log(
      `Musicaly audio resolver listening on http://0.0.0.0:${listenTarget}`,
    );
    startCacheRefreshJob();
  });
} else {
  server.listen(listenTarget, () => {
    console.log(`Musicaly audio resolver listening on ${listenTarget}`);
    startCacheRefreshJob();
  });
}
