const express = require('express');
const fs = require('fs');
const path = require('path');
const fetch = require('node-fetch');
const router = express.Router();

const SPOTIFY_API_URL = 'https://api.spotify.com/v1';
const SPOTIFY_TOKEN_URL = 'https://accounts.spotify.com/api/token';
const GENRE_CACHE_FILE = path.join(__dirname, '../../.genre-cache.json');
const TODAYS_TOP_HITS_PLAYLIST_ID = '37i9dQZF1DXcBWIGoYBM5M';

let cachedAppToken = null;
let cachedAppTokenExpiresAt = 0;
let genreCache = loadGenreCache();

function loadGenreCache() {
    try {
        return JSON.parse(fs.readFileSync(GENRE_CACHE_FILE, 'utf8'));
    } catch {
        return {};
    }
}

function saveGenreCache() {
    try {
        fs.writeFileSync(GENRE_CACHE_FILE, JSON.stringify(genreCache, null, 2));
    } catch (error) {
        console.error('Failed to save genre cache:', error.message);
    }
}

const requireAuth = (req, res, next) => {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
        return res.status(401).json({ error: 'No authorization token provided' });
    }
    req.accessToken = authHeader.substring(7);
    next();
};

// GET /spotify/search
router.get('/search', requireAuth, async (req, res) => {
    const { q, limit = 20 } = req.query;

    if (!q || q.trim().length === 0) {
        return res.status(400).json({ error: 'Search query is required' });
    }

    try {
        const params = new URLSearchParams({
            q: q.trim(),
            type: 'track',
            limit: Math.min(parseInt(limit) || 20, 50)
        });

        const response = await fetch(`${SPOTIFY_API_URL}/search?${params.toString()}`, {
            headers: { 'Authorization': `Bearer ${req.accessToken}` }
        });

        if (!response.ok) {
            if (response.status === 401) return res.status(401).json({ error: 'Token expired' });
            return res.status(response.status).json({ error: 'Search failed' });
        }

        const data = await response.json();
        const tracks = data.tracks.items.map(formatTrack).filter(Boolean);

        res.json({ tracks, total: data.tracks.total, query: q });
    } catch (error) {
        console.error('Error searching tracks:', error);
        res.status(500).json({ error: 'Failed to search tracks' });
    }
});

/**
 * GET /spotify/my-tracks-with-bpm
 * Fetches tracks from the user's saved songs and playlists, plus Spotify's
 * Today's Top Hits playlist, then filters by BPM (tempo).
 * Query params:
 *   - minBpm: minimum BPM filter
 *   - maxBpm: maximum BPM filter
 * Response includes exactMatch, closeMatch (±5), and topHitsMatch.
 */
router.get('/my-tracks-with-bpm', requireAuth, async (req, res) => {
    const { minBpm, maxBpm } = req.query;

    if (!minBpm || !maxBpm) {
        return res.status(400).json({ error: 'minBpm and maxBpm are required' });
    }

    const targetMin = parseFloat(minBpm);
    const targetMax = parseFloat(maxBpm);

    try {
        console.log(`🎵 Fetching user library + Today's Top Hits for BPM range ${targetMin}-${targetMax}...`);

        // Fetch saved tracks, user playlist tracks, and Today's Top Hits in parallel
        const [savedTracks, playlistTracks, topHitsTracks] = await Promise.all([
            fetchAllSavedTracks(req.accessToken),
            fetchAllPlaylistTracks(req.accessToken),
            fetchTodaysTopHitsTracks(req.accessToken).catch((error) => {
                console.error("Failed to fetch Today's Top Hits:", error.message);
                return [];
            })
        ]);

        // Deduplicate library tracks by ID
        const trackMap = new Map();
        for (const t of [...savedTracks, ...playlistTracks]) {
            if (!trackMap.has(t.id)) {
                trackMap.set(t.id, t);
            }
        }

        const allTracks = Array.from(trackMap.values());
        console.log(`📊 Found ${allTracks.length} unique library tracks, ${topHitsTracks.length} Top Hits tracks`);

        const expandedMin = targetMin - 5;
        const expandedMax = targetMax + 5;
        const midpoint = (targetMin + targetMax) / 2;

        // Collect all IDs that need BPM (library + top hits)
        const idsNeedingBpm = [...new Set([
            ...allTracks.map(t => t.id),
            ...topHitsTracks.map(t => t.id)
        ])];

        const tempoMap = new Map();
        if (idsNeedingBpm.length > 0) {
            const audioFeatures = await fetchAudioFeaturesInBatches(idsNeedingBpm, req.accessToken);
            for (const f of audioFeatures) {
                if (f && f.id && f.tempo) {
                    tempoMap.set(f.id, f.tempo);
                }
            }
        }

        const exactMatch = [];
        const closeMatch = [];

        for (const track of allTracks) {
            const bpm = tempoMap.get(track.id);
            if (!bpm) continue;

            const enrichedTrack = { ...track, bpm: Math.round(bpm) };

            if (bpm >= targetMin && bpm <= targetMax) {
                exactMatch.push(enrichedTrack);
            } else if (bpm >= expandedMin && bpm <= expandedMax) {
                closeMatch.push(enrichedTrack);
            }
        }

        const libraryMatchIds = new Set([...exactMatch, ...closeMatch].map(t => t.id));
        const topHitsMatch = [];

        for (const track of topHitsTracks) {
            if (libraryMatchIds.has(track.id)) continue;

            const bpm = tempoMap.get(track.id);
            if (!bpm) continue;

            // Chart pop is often half (or double) a running cadence — treat those as matches too.
            if (tempoMatchesCadence(bpm, expandedMin, expandedMax)) {
                topHitsMatch.push({ ...track, bpm: Math.round(bpm) });
            }
        }

        const matchingTracks = [...exactMatch, ...closeMatch, ...topHitsMatch];
        const genreLookup = matchingTracks.length > 0
            ? await resolveTrackGenres(matchingTracks, req.accessToken)
            : { type: 'id', map: new Map() };

        const attachGenres = (track) => {
            const genres = collectTrackGenres(track, genreLookup);
            const { artistIds: _artistIds, artistNames: _artistNames, ...rest } = track;
            return { ...rest, genres };
        };

        const exactWithGenres = exactMatch.map(attachGenres);
        const closeWithGenres = closeMatch.map(attachGenres);
        const topHitsWithGenres = topHitsMatch.map(attachGenres);

        const byDistance = (a, b) => Math.abs(a.bpm - midpoint) - Math.abs(b.bpm - midpoint);
        const byCadenceDistance = (a, b) =>
            cadenceDistance(a.bpm, midpoint) - cadenceDistance(b.bpm, midpoint);
        exactWithGenres.sort(byDistance);
        closeWithGenres.sort(byDistance);
        topHitsWithGenres.sort(byCadenceDistance);

        console.log(
            `✅ BPM filter results: ${exactWithGenres.length} exact, ${closeWithGenres.length} close (±5), ${topHitsWithGenres.length} top hits`
        );

        res.json({
            exactMatch: exactWithGenres,
            closeMatch: closeWithGenres,
            topHitsMatch: topHitsWithGenres,
            totalScanned: allTracks.length
        });

    } catch (error) {
        if (error.status === 401) {
            return res.status(401).json({ error: 'Token expired' });
        }
        console.error('Error fetching tracks with BPM:', error);
        res.status(500).json({ error: 'Failed to fetch library tracks' });
    }
});

// POST /spotify/create-playlist
router.post('/create-playlist', requireAuth, async (req, res) => {
    const { name, trackUris, description, public: isPublic = false } = req.body;

    if (!name || name.trim().length === 0) {
        return res.status(400).json({ error: 'Playlist name is required' });
    }
    if (!trackUris || !Array.isArray(trackUris) || trackUris.length === 0) {
        return res.status(400).json({ error: 'At least one track URI is required' });
    }

    const validUris = trackUris.filter(uri =>
        typeof uri === 'string' && uri.startsWith('spotify:track:')
    );
    if (validUris.length === 0) {
        return res.status(400).json({ error: 'No valid Spotify track URIs provided' });
    }

    try {
        const createResponse = await fetch(`${SPOTIFY_API_URL}/me/playlists`, {
            method: 'POST',
            headers: {
                'Authorization': `Bearer ${req.accessToken}`,
                'Content-Type': 'application/json'
            },
            body: JSON.stringify({
                name: name.trim(),
                description: description || 'Created with PaceSync 🏃',
                public: isPublic
            })
        });

        if (!createResponse.ok) {
            const errorData = await createResponse.json();
            console.error('Playlist creation error:', errorData);
            return res.status(createResponse.status).json({ error: 'Failed to create playlist' });
        }

        const playlist = await createResponse.json();

        // Add tracks in chunks of 100
        for (const chunk of chunkArray(validUris, 100)) {
            const addResponse = await fetch(`${SPOTIFY_API_URL}/playlists/${playlist.id}/items`, {
                method: 'POST',
                headers: {
                    'Authorization': `Bearer ${req.accessToken}`,
                    'Content-Type': 'application/json'
                },
                body: JSON.stringify({ uris: chunk })
            });
            if (!addResponse.ok) {
                const errorData = await addResponse.json().catch(() => ({}));
                console.error('Add tracks error:', errorData);
                return res.status(addResponse.status).json({ error: 'Playlist created but failed to add tracks' });
            }
        }

        console.log(`✅ Created playlist "${name}" with ${validUris.length} tracks`);

        res.json({
            success: true,
            playlist: {
                id: playlist.id,
                name: playlist.name,
                url: playlist.external_urls.spotify,
                uri: playlist.uri,
                trackCount: validUris.length
            }
        });

    } catch (error) {
        console.error('Error creating playlist:', error);
        res.status(500).json({ error: 'Failed to create playlist' });
    }
});

// ==================== HELPER FUNCTIONS ====================

function formatTrack(track) {
    if (!track || !track.id || !track.uri) return null;
    const artistNames = Array.isArray(track.artists)
        ? track.artists.map(a => a.name).filter(Boolean)
        : [];
    return {
        id: track.id,
        uri: track.uri,
        name: track.name,
        artists: artistNames.join(', '),
        artistNames,
        artistIds: Array.isArray(track.artists) ? track.artists.map(a => a.id).filter(Boolean) : [],
        album: track.album?.name || '',
        albumArt: track.album?.images?.[0]?.url || null,
        albumArtSmall: track.album?.images?.[2]?.url || track.album?.images?.[0]?.url || null,
        durationMs: track.duration_ms || 0,
        previewUrl: track.preview_url,
        explicit: track.explicit
    };
}

function normalizeGenre(genre) {
    return String(genre || '')
        .trim()
        .toLowerCase()
        .replace(/\s*\/\s*/g, ' / ');
}

function collectTrackGenres(track, genreLookup) {
    const genres = new Set();
    if (genreLookup.type === 'id') {
        for (const id of track.artistIds || []) {
            for (const genre of genreLookup.map.get(id) || []) {
                genres.add(genre);
            }
        }
    } else {
        for (const name of track.artistNames || []) {
            for (const genre of genreLookup.map.get(name.trim().toLowerCase()) || []) {
                genres.add(genre);
            }
        }
    }
    return Array.from(genres);
}

async function resolveTrackGenres(tracks, accessToken) {
    const artistIds = tracks.flatMap(t => t.artistIds || []);
    const byId = await fetchArtistGenres(artistIds, accessToken);
    if (byId.size > 0) {
        return { type: 'id', map: byId };
    }

    const artistNames = tracks.flatMap(t => t.artistNames || []);
    const byName = await fetchGenresFromDeezer(artistNames);
    return { type: 'name', map: byName };
}

async function getSpotifyAppToken() {
    if (cachedAppToken && Date.now() < cachedAppTokenExpiresAt) {
        return cachedAppToken;
    }

    const { SPOTIFY_CLIENT_ID, SPOTIFY_CLIENT_SECRET } = process.env;
    if (!SPOTIFY_CLIENT_ID || !SPOTIFY_CLIENT_SECRET) {
        return null;
    }

    const response = await fetch(SPOTIFY_TOKEN_URL, {
        method: 'POST',
        headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Authorization': 'Basic ' + Buffer.from(`${SPOTIFY_CLIENT_ID}:${SPOTIFY_CLIENT_SECRET}`).toString('base64')
        },
        body: new URLSearchParams({ grant_type: 'client_credentials' })
    });

    if (!response.ok) {
        const errorData = await response.json().catch(() => ({}));
        console.error('Failed to get Spotify app token:', response.status, errorData);
        return null;
    }

    const data = await response.json();
    cachedAppToken = data.access_token;
    // Refresh a minute early to avoid edge expiry
    cachedAppTokenExpiresAt = Date.now() + ((data.expires_in || 3600) - 60) * 1000;
    return cachedAppToken;
}

async function fetchArtistsBatch(batch, accessToken) {
    const response = await fetch(`${SPOTIFY_API_URL}/artists?ids=${batch.join(',')}`, {
        headers: { 'Authorization': `Bearer ${accessToken}` }
    });
    return response;
}

async function fetchArtistGenres(artistIds, accessToken) {
    const genreMap = new Map();
    const uniqueIds = [...new Set((artistIds || []).filter(Boolean))];
    if (uniqueIds.length === 0) {
        return genreMap;
    }

    let token = accessToken;
    let usedAppToken = false;
    let loggedRestriction = false;

    for (const batch of chunkArray(uniqueIds, 50)) {
        let response = await fetchArtistsBatch(batch, token);

        // User tokens are often blocked from /artists (403). Fall back to app credentials.
        if ((response.status === 403 || response.status === 401) && !usedAppToken) {
            if (!loggedRestriction) {
                console.log(`⚠️ Spotify /artists unavailable (${response.status}) with user token, trying app token`);
                loggedRestriction = true;
            }
            const appToken = await getSpotifyAppToken();
            if (appToken) {
                token = appToken;
                usedAppToken = true;
                response = await fetchArtistsBatch(batch, token);
            }
        }

        if (response.status === 401 && !usedAppToken) {
            throw tokenExpiredError();
        }
        if (!response.ok) {
            const errorData = await response.json().catch(() => ({}));
            console.error(`Error fetching artists: ${response.status}`, errorData);
            continue;
        }

        const data = await response.json();
        for (const artist of data.artists || []) {
            if (artist?.id) {
                genreMap.set(artist.id, artist.genres || []);
            }
        }
    }

    console.log(`  🎸 Got genres for ${genreMap.size}/${uniqueIds.length} artists${usedAppToken ? ' (app token)' : ''}`);
    return genreMap;
}

async function fetchGenresFromDeezer(artistNames) {
    const genreMap = new Map();
    const uniqueNames = [...new Set(
        (artistNames || [])
            .map(name => String(name || '').trim())
            .filter(Boolean)
    )];

    if (uniqueNames.length === 0) {
        return genreMap;
    }

    const pending = [];
    for (const name of uniqueNames) {
        const key = name.toLowerCase();
        if (Array.isArray(genreCache[key])) {
            if (genreCache[key].length > 0) {
                genreMap.set(key, genreCache[key]);
            }
        } else {
            pending.push(name);
        }
    }

    console.log(`  🎸 Deezer genre lookup: ${genreMap.size} cached, ${pending.length} to fetch`);

    for (const batch of chunkArray(pending, 6)) {
        await Promise.all(batch.map(async (name) => {
            const key = name.toLowerCase();
            try {
                const genres = await fetchDeezerGenresForArtist(name);
                genreCache[key] = genres;
                if (genres.length > 0) {
                    genreMap.set(key, genres);
                }
            } catch (error) {
                console.error(`Deezer genre error for "${name}":`, error.message);
                genreCache[key] = [];
            }
        }));
    }

    saveGenreCache();
    console.log(`  🎸 Got genres for ${genreMap.size}/${uniqueNames.length} artists (Deezer)`);
    return genreMap;
}

async function fetchDeezerGenresForArtist(artistName) {
    const searchResponse = await fetch(
        `https://api.deezer.com/search/artist?q=${encodeURIComponent(artistName)}&limit=1`
    );
    if (!searchResponse.ok) return [];

    const searchData = await searchResponse.json();
    const artist = searchData.data?.[0];
    if (!artist?.id) return [];

    const topResponse = await fetch(`https://api.deezer.com/artist/${artist.id}/top?limit=1`);
    if (!topResponse.ok) return [];

    const topData = await topResponse.json();
    const albumId = topData.data?.[0]?.album?.id;
    if (!albumId) return [];

    const albumResponse = await fetch(`https://api.deezer.com/album/${albumId}`);
    if (!albumResponse.ok) return [];

    const album = await albumResponse.json();
    const genres = (album.genres?.data || [])
        .map(g => normalizeGenre(g.name))
        .filter(Boolean);

    return [...new Set(genres)];
}

async function fetchAllSavedTracks(accessToken) {
    const tracks = [];
    let url = `${SPOTIFY_API_URL}/me/tracks?limit=50`;

    while (url) {
        const response = await fetch(url, {
            headers: { 'Authorization': `Bearer ${accessToken}` }
        });

        if (response.status === 401) {
            throw tokenExpiredError();
        }
        if (!response.ok) {
            console.error(`Error fetching saved tracks: ${response.status}`);
            break;
        }

        const data = await response.json();
        for (const item of data.items) {
            const formatted = formatTrack(item.track || item.item);
            if (formatted) tracks.push(formatted);
        }

        url = data.next;
        // Safety cap at 500 saved songs to avoid extremely long requests
        if (tracks.length >= 500) break;
    }

    console.log(`  📚 Fetched ${tracks.length} saved tracks`);
    return tracks;
}

async function fetchTodaysTopHitsTracks(accessToken) {
    // Spotify Web API returns 404/403 for many editorial playlists now.
    // Try the API first, then fall back to the public embed page track list.
    try {
        const apiTracks = await fetchPlaylistTracksViaApi(TODAYS_TOP_HITS_PLAYLIST_ID, accessToken);
        if (apiTracks.length > 0) {
            console.log(`  🔥 Fetched ${apiTracks.length} Today's Top Hits tracks (API)`);
            return apiTracks;
        }
    } catch (error) {
        if (error.status === 401) throw error;
        console.log(`  ⚠️ Top Hits API unavailable (${error.message}), using embed fallback`);
    }

    const embedTracks = await fetchPlaylistTracksViaEmbed(TODAYS_TOP_HITS_PLAYLIST_ID);
    console.log(`  🔥 Fetched ${embedTracks.length} Today's Top Hits tracks (embed)`);
    return embedTracks;
}

async function fetchPlaylistTracksViaApi(playlistId, accessToken) {
    const tracks = [];
    let trackUrl = `${SPOTIFY_API_URL}/playlists/${playlistId}/items?limit=100`;

    while (trackUrl) {
        const response = await fetch(trackUrl, {
            headers: { 'Authorization': `Bearer ${accessToken}` }
        });

        if (response.status === 401) {
            throw tokenExpiredError();
        }
        if (!response.ok) {
            const errorData = await response.json().catch(() => ({}));
            const err = new Error(errorData.error?.message || `status ${response.status}`);
            err.status = response.status;
            throw err;
        }

        const data = await response.json();
        for (const item of data.items || []) {
            const formatted = formatTrack(item.track);
            if (formatted) tracks.push(formatted);
        }

        trackUrl = data.next;
    }

    return dedupeTracks(tracks);
}

async function fetchPlaylistTracksViaEmbed(playlistId) {
    const response = await fetch(`https://open.spotify.com/embed/playlist/${playlistId}`, {
        headers: {
            'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36',
            'Accept-Language': 'en'
        }
    });

    if (!response.ok) {
        throw new Error(`embed fetch failed (${response.status})`);
    }

    const html = await response.text();
    const trackList = parseEmbedTrackList(html);
    if (trackList.length === 0) {
        throw new Error('embed trackList empty');
    }

    return dedupeTracks(trackList.map(formatEmbedTrack).filter(Boolean));
}

function parseEmbedTrackList(html) {
    const marker = '"trackList":';
    const idx = html.indexOf(marker);
    if (idx === -1) return [];

    const slice = html.slice(idx + marker.length);
    let depth = 0;
    let end = -1;
    for (let i = 0; i < slice.length; i++) {
        const ch = slice[i];
        if (ch === '[') depth++;
        else if (ch === ']') {
            depth--;
            if (depth === 0) {
                end = i;
                break;
            }
        }
    }
    if (end === -1) return [];

    try {
        return JSON.parse(slice.slice(0, end + 1));
    } catch {
        return [];
    }
}

function formatEmbedTrack(item) {
    const uri = item?.uri;
    if (!uri || !uri.startsWith('spotify:track:')) return null;
    const id = uri.slice('spotify:track:'.length);
    const artist = item.subtitle || '';
    return {
        id,
        uri,
        name: item.title || '',
        artists: artist,
        artistNames: artist ? [artist] : [],
        artistIds: [],
        album: "Today's Top Hits",
        albumArt: null,
        albumArtSmall: null,
        durationMs: item.duration || 0,
        previewUrl: item.audioPreview?.url || null,
        explicit: !!item.isExplicit
    };
}

function dedupeTracks(tracks) {
    const unique = new Map();
    for (const track of tracks) {
        if (track?.id && !unique.has(track.id)) {
            unique.set(track.id, track);
        }
    }
    return Array.from(unique.values());
}

/** Running cadence can lock to tempo, half-time, or double-time. */
function tempoCandidates(bpm) {
    return [bpm, bpm * 2, bpm / 2];
}

function tempoMatchesCadence(bpm, min, max) {
    return tempoCandidates(bpm).some((tempo) => tempo >= min && tempo <= max);
}

function cadenceDistance(bpm, midpoint) {
    return Math.min(...tempoCandidates(bpm).map((tempo) => Math.abs(tempo - midpoint)));
}

async function fetchAllPlaylistTracks(accessToken) {
    const tracks = [];

    // First get all user playlists
    let playlistUrl = `${SPOTIFY_API_URL}/me/playlists?limit=50`;
    const playlists = [];

    while (playlistUrl) {
        const response = await fetch(playlistUrl, {
            headers: { 'Authorization': `Bearer ${accessToken}` }
        });

        if (response.status === 401) {
            throw tokenExpiredError();
        }
        if (!response.ok) break;

        const data = await response.json();
        playlists.push(...data.items);
        playlistUrl = data.next;

        if (playlists.length >= 50) break;
    }

    console.log(`  📋 Found ${playlists.length} playlists`);

    // Get tracks from each playlist (limit per playlist for speed)
    for (const playlist of playlists) {
        let trackUrl = `${SPOTIFY_API_URL}/playlists/${playlist.id}/items?limit=100`;

        while (trackUrl) {
            const response = await fetch(trackUrl, {
                headers: { 'Authorization': `Bearer ${accessToken}` }
            });

            if (!response.ok) break;

            const data = await response.json();
            for (const item of data.items || []) {
                const formatted = formatTrack(item.item || item.track);
                if (formatted) tracks.push(formatted);
            }

            trackUrl = data.next;
            // Limit per playlist
            if (tracks.length >= 2000) break;
        }

        if (tracks.length >= 2000) break;
    }

    console.log(`  📋 Fetched ${tracks.length} playlist tracks`);
    return tracks;
}

async function fetchAudioFeaturesInBatches(trackIds, accessToken) {
    const allFeatures = [];
    const batches = chunkArray(trackIds, 40);
    let provider = 'spotify';

    for (const batch of batches) {
        if (provider === 'spotify') {
            const result = await fetchSpotifyAudioFeatures(batch, accessToken);
            if (result.ok) {
                allFeatures.push(...result.features);
                continue;
            }
            console.log(`⚠️ Spotify audio-features unavailable (${result.status}), falling back to ReccoBeats`);
            provider = 'reccobeats';
        }

        const reccoFeatures = await fetchReccoBeatsAudioFeatures(batch);
        allFeatures.push(...reccoFeatures);
    }

    const withTempo = allFeatures.filter(f => f && f.tempo).length;
    console.log(`  🎵 Got BPM for ${withTempo}/${trackIds.length} tracks via ${provider}`);
    return allFeatures;
}

async function fetchSpotifyAudioFeatures(ids, accessToken) {
    const response = await fetch(`${SPOTIFY_API_URL}/audio-features?ids=${ids.join(',')}`, {
        headers: { 'Authorization': `Bearer ${accessToken}` }
    });

    if (!response.ok) {
        return { ok: false, status: response.status };
    }

    const data = await response.json();
    return { ok: true, features: data.audio_features || [] };
}

async function fetchReccoBeatsAudioFeatures(ids) {
    try {
        const response = await fetch(`https://api.reccobeats.com/v1/audio-features?ids=${ids.join(',')}`, {
            headers: { 'Accept': 'application/json' }
        });

        if (!response.ok) {
            console.error(`ReccoBeats request failed: ${response.status}`);
            return [];
        }

        const data = await response.json();
        return (data.content || [])
            .map((item) => {
                const spotifyId = (item.href || '').split('/').pop();
                if (!spotifyId || !item.tempo) return null;
                return { id: spotifyId, tempo: item.tempo };
            })
            .filter(Boolean);
    } catch (error) {
        console.error('ReccoBeats request error:', error.message);
        return [];
    }
}

function tokenExpiredError() {
    const err = new Error('Spotify token expired');
    err.status = 401;
    return err;
}

function chunkArray(array, size) {
    const chunks = [];
    for (let i = 0; i < array.length; i += size) {
        chunks.push(array.slice(i, i + size));
    }
    return chunks;
}

module.exports = router;
