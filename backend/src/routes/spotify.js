const express = require('express');
const fetch = require('node-fetch');
const router = express.Router();

const SPOTIFY_API_URL = 'https://api.spotify.com/v1';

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
 * Fetches ALL tracks from user's saved songs and playlists,
 * then gets BPM (tempo) for each via Audio Features API.
 * Query params:
 *   - minBpm: minimum BPM filter
 *   - maxBpm: maximum BPM filter
 */
router.get('/my-tracks-with-bpm', requireAuth, async (req, res) => {
    const { minBpm, maxBpm } = req.query;

    if (!minBpm || !maxBpm) {
        return res.status(400).json({ error: 'minBpm and maxBpm are required' });
    }

    const targetMin = parseFloat(minBpm);
    const targetMax = parseFloat(maxBpm);

    try {
        console.log(`🎵 Fetching user library for BPM range ${targetMin}-${targetMax}...`);

        // Fetch saved tracks and playlist tracks in parallel
        const [savedTracks, playlistTracks] = await Promise.all([
            fetchAllSavedTracks(req.accessToken),
            fetchAllPlaylistTracks(req.accessToken)
        ]);

        // Deduplicate by track ID
        const trackMap = new Map();
        for (const t of [...savedTracks, ...playlistTracks]) {
            if (!trackMap.has(t.id)) {
                trackMap.set(t.id, t);
            }
        }

        const allTracks = Array.from(trackMap.values());
        console.log(`📊 Found ${allTracks.length} unique tracks total`);

        if (allTracks.length === 0) {
            return res.json({ exactMatch: [], closeMatch: [], totalScanned: 0 });
        }

        // Get audio features (BPM) in batches of 100
        const trackIds = allTracks.map(t => t.id);
        const audioFeatures = await fetchAudioFeaturesInBatches(trackIds, req.accessToken);

        // Build a map of trackId -> tempo
        const tempoMap = new Map();
        for (const f of audioFeatures) {
            if (f && f.id && f.tempo) {
                tempoMap.set(f.id, f.tempo);
            }
        }

        // Attach BPM to tracks and filter
        const exactMatch = [];
        const closeMatch = [];
        const expandedMin = targetMin - 5;
        const expandedMax = targetMax + 5;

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

        const matchingTracks = [...exactMatch, ...closeMatch];
        const artistIds = matchingTracks.flatMap(t => t.artistIds || []);
        const genreByArtist = await fetchArtistGenres(artistIds, req.accessToken);

        const attachGenres = (track) => {
            const genres = new Set();
            for (const id of track.artistIds || []) {
                for (const genre of genreByArtist.get(id) || []) {
                    genres.add(genre);
                }
            }
            const { artistIds: _artistIds, ...rest } = track;
            return { ...rest, genres: Array.from(genres) };
        };

        const exactWithGenres = exactMatch.map(attachGenres);
        const closeWithGenres = closeMatch.map(attachGenres);

        // Sort: exact matches by how close to midpoint, close matches by distance
        const midpoint = (targetMin + targetMax) / 2;
        exactWithGenres.sort((a, b) => Math.abs(a.bpm - midpoint) - Math.abs(b.bpm - midpoint));
        closeWithGenres.sort((a, b) => Math.abs(a.bpm - midpoint) - Math.abs(b.bpm - midpoint));

        console.log(`✅ BPM filter results: ${exactWithGenres.length} exact, ${closeWithGenres.length} close (±5)`);

        res.json({
            exactMatch: exactWithGenres,
            closeMatch: closeWithGenres,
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
    return {
        id: track.id,
        uri: track.uri,
        name: track.name,
        artists: Array.isArray(track.artists) ? track.artists.map(a => a.name).join(', ') : '',
        artistIds: Array.isArray(track.artists) ? track.artists.map(a => a.id).filter(Boolean) : [],
        album: track.album?.name || '',
        albumArt: track.album?.images?.[0]?.url || null,
        albumArtSmall: track.album?.images?.[2]?.url || track.album?.images?.[0]?.url || null,
        durationMs: track.duration_ms || 0,
        previewUrl: track.preview_url,
        explicit: track.explicit
    };
}

async function fetchArtistGenres(artistIds, accessToken) {
    const genreMap = new Map();
    const uniqueIds = [...new Set((artistIds || []).filter(Boolean))];
    if (uniqueIds.length === 0) {
        return genreMap;
    }

    for (const batch of chunkArray(uniqueIds, 50)) {
        const response = await fetch(`${SPOTIFY_API_URL}/artists?ids=${batch.join(',')}`, {
            headers: { 'Authorization': `Bearer ${accessToken}` }
        });

        if (response.status === 401) {
            throw tokenExpiredError();
        }
        if (!response.ok) {
            console.error(`Error fetching artists: ${response.status}`);
            continue;
        }

        const data = await response.json();
        for (const artist of data.artists || []) {
            if (artist?.id) {
                genreMap.set(artist.id, artist.genres || []);
            }
        }
    }

    console.log(`  🎸 Got genres for ${genreMap.size}/${uniqueIds.length} artists`);
    return genreMap;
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
