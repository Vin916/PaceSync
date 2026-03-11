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
        const tracks = data.tracks.items.map(formatTrack);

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

        // Sort: exact matches by how close to midpoint, close matches by distance
        const midpoint = (targetMin + targetMax) / 2;
        exactMatch.sort((a, b) => Math.abs(a.bpm - midpoint) - Math.abs(b.bpm - midpoint));
        closeMatch.sort((a, b) => Math.abs(a.bpm - midpoint) - Math.abs(b.bpm - midpoint));

        console.log(`✅ BPM filter results: ${exactMatch.length} exact, ${closeMatch.length} close (±5)`);

        res.json({
            exactMatch,
            closeMatch,
            totalScanned: allTracks.length
        });

    } catch (error) {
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
        const userResponse = await fetch(`${SPOTIFY_API_URL}/me`, {
            headers: { 'Authorization': `Bearer ${req.accessToken}` }
        });
        if (!userResponse.ok) {
            return res.status(userResponse.status).json({ error: 'Failed to get user info' });
        }
        const user = await userResponse.json();

        const createResponse = await fetch(`${SPOTIFY_API_URL}/users/${user.id}/playlists`, {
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
            await fetch(`${SPOTIFY_API_URL}/playlists/${playlist.id}/tracks`, {
                method: 'POST',
                headers: {
                    'Authorization': `Bearer ${req.accessToken}`,
                    'Content-Type': 'application/json'
                },
                body: JSON.stringify({ uris: chunk })
            });
        }

        console.log(`✅ Created playlist "${name}" with ${validUris.length} tracks for ${user.id}`);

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
    return {
        id: track.id,
        uri: track.uri,
        name: track.name,
        artists: track.artists.map(a => a.name).join(', '),
        album: track.album.name,
        albumArt: track.album.images[0]?.url || null,
        albumArtSmall: track.album.images[2]?.url || track.album.images[0]?.url || null,
        durationMs: track.duration_ms,
        previewUrl: track.preview_url,
        explicit: track.explicit
    };
}

async function fetchAllSavedTracks(accessToken) {
    const tracks = [];
    let url = `${SPOTIFY_API_URL}/me/tracks?limit=50`;

    while (url) {
        const response = await fetch(url, {
            headers: { 'Authorization': `Bearer ${accessToken}` }
        });

        if (!response.ok) {
            console.error(`Error fetching saved tracks: ${response.status}`);
            break;
        }

        const data = await response.json();
        for (const item of data.items) {
            if (item.track) {
                tracks.push(formatTrack(item.track));
            }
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

        if (!response.ok) break;

        const data = await response.json();
        playlists.push(...data.items);
        playlistUrl = data.next;

        if (playlists.length >= 50) break;
    }

    console.log(`  📋 Found ${playlists.length} playlists`);

    // Get tracks from each playlist (limit per playlist for speed)
    for (const playlist of playlists) {
        let trackUrl = `${SPOTIFY_API_URL}/playlists/${playlist.id}/tracks?limit=100&fields=items(track(id,uri,name,artists,album,duration_ms,preview_url,explicit)),next`;

        while (trackUrl) {
            const response = await fetch(trackUrl, {
                headers: { 'Authorization': `Bearer ${accessToken}` }
            });

            if (!response.ok) break;

            const data = await response.json();
            for (const item of data.items) {
                if (item.track && item.track.id) {
                    tracks.push(formatTrack(item.track));
                }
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
    const batches = chunkArray(trackIds, 100);

    for (const batch of batches) {
        const ids = batch.join(',');
        const response = await fetch(`${SPOTIFY_API_URL}/audio-features?ids=${ids}`, {
            headers: { 'Authorization': `Bearer ${accessToken}` }
        });

        if (!response.ok) {
            console.error(`Audio features request failed: ${response.status}`);
            continue;
        }

        const data = await response.json();
        if (data.audio_features) {
            allFeatures.push(...data.audio_features);
        }
    }

    return allFeatures;
}

function chunkArray(array, size) {
    const chunks = [];
    for (let i = 0; i < array.length; i += size) {
        chunks.push(array.slice(i, i + size));
    }
    return chunks;
}

module.exports = router;
