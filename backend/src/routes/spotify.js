const express = require('express');
const fetch = require('node-fetch');
const router = express.Router();

const SPOTIFY_API_URL = 'https://api.spotify.com/v1';

// Middleware to extract access token
const requireAuth = (req, res, next) => {
    const authHeader = req.headers.authorization;

    if (!authHeader || !authHeader.startsWith('Bearer ')) {
        return res.status(401).json({ error: 'No authorization token provided' });
    }

    req.accessToken = authHeader.substring(7);
    next();
};

/**
 * GET /spotify/search
 * Search for tracks on Spotify
 * Query params:
 *   - q: search query (required)
 *   - limit: number of results (default: 20, max: 50)
 */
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
            if (response.status === 401) {
                return res.status(401).json({ error: 'Token expired or invalid' });
            }
            const errorData = await response.json();
            console.error('Spotify search error:', errorData);
            return res.status(response.status).json({ error: 'Search failed' });
        }

        const data = await response.json();

        // Transform to cleaner format
        const tracks = data.tracks.items.map(track => ({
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
        }));

        res.json({
            tracks,
            total: data.tracks.total,
            query: q
        });

    } catch (error) {
        console.error('Error searching tracks:', error);
        res.status(500).json({ error: 'Failed to search tracks' });
    }
});

/**
 * POST /spotify/create-playlist
 * Create a new playlist and add tracks to it
 * Body:
 *   - name: playlist name (required)
 *   - trackUris: array of Spotify track URIs (required, min 1)
 *   - description: playlist description (optional)
 *   - public: whether playlist is public (default: false)
 */
router.post('/create-playlist', requireAuth, async (req, res) => {
    const { name, trackUris, description, public: isPublic = false } = req.body;

    // Validation
    if (!name || name.trim().length === 0) {
        return res.status(400).json({ error: 'Playlist name is required' });
    }

    if (!trackUris || !Array.isArray(trackUris) || trackUris.length === 0) {
        return res.status(400).json({ error: 'At least one track URI is required' });
    }

    // Validate track URIs format
    const validUris = trackUris.filter(uri => 
        typeof uri === 'string' && uri.startsWith('spotify:track:')
    );

    if (validUris.length === 0) {
        return res.status(400).json({ error: 'No valid Spotify track URIs provided' });
    }

    try {
        // First, get the current user's ID
        const userResponse = await fetch(`${SPOTIFY_API_URL}/me`, {
            headers: { 'Authorization': `Bearer ${req.accessToken}` }
        });

        if (!userResponse.ok) {
            if (userResponse.status === 401) {
                return res.status(401).json({ error: 'Token expired or invalid' });
            }
            return res.status(userResponse.status).json({ error: 'Failed to get user info' });
        }

        const user = await userResponse.json();
        const userId = user.id;

        // Create the playlist
        const createResponse = await fetch(`${SPOTIFY_API_URL}/users/${userId}/playlists`, {
            method: 'POST',
            headers: {
                'Authorization': `Bearer ${req.accessToken}`,
                'Content-Type': 'application/json'
            },
            body: JSON.stringify({
                name: name.trim(),
                description: description || `Created with PaceSync 🏃`,
                public: isPublic
            })
        });

        if (!createResponse.ok) {
            const errorData = await createResponse.json();
            console.error('Playlist creation error:', errorData);
            return res.status(createResponse.status).json({ error: 'Failed to create playlist' });
        }

        const playlist = await createResponse.json();

        // Add tracks to the playlist (Spotify allows max 100 at a time)
        const chunkedUris = chunkArray(validUris, 100);
        
        for (const uriChunk of chunkedUris) {
            const addTracksResponse = await fetch(`${SPOTIFY_API_URL}/playlists/${playlist.id}/tracks`, {
                method: 'POST',
                headers: {
                    'Authorization': `Bearer ${req.accessToken}`,
                    'Content-Type': 'application/json'
                },
                body: JSON.stringify({
                    uris: uriChunk
                })
            });

            if (!addTracksResponse.ok) {
                console.error('Error adding tracks to playlist');
                // Continue anyway, playlist is created
            }
        }

        console.log(`✅ Created playlist "${name}" with ${validUris.length} tracks for user ${userId}`);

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

/**
 * GET /spotify/recommendations
 * Get track recommendations based on seed tracks (for future use)
 * Query params:
 *   - seedTracks: comma-separated track IDs
 *   - minTempo: minimum BPM
 *   - maxTempo: maximum BPM
 *   - limit: number of results
 */
router.get('/recommendations', requireAuth, async (req, res) => {
    const { seedTracks, minTempo, maxTempo, limit = 20 } = req.query;

    if (!seedTracks) {
        return res.status(400).json({ error: 'seedTracks is required' });
    }

    try {
        const params = new URLSearchParams({
            seed_tracks: seedTracks,
            limit: Math.min(parseInt(limit) || 20, 100)
        });

        if (minTempo) params.append('min_tempo', minTempo);
        if (maxTempo) params.append('max_tempo', maxTempo);

        const response = await fetch(`${SPOTIFY_API_URL}/recommendations?${params.toString()}`, {
            headers: { 'Authorization': `Bearer ${req.accessToken}` }
        });

        if (!response.ok) {
            if (response.status === 401) {
                return res.status(401).json({ error: 'Token expired or invalid' });
            }
            return res.status(response.status).json({ error: 'Failed to get recommendations' });
        }

        const data = await response.json();

        const tracks = data.tracks.map(track => ({
            id: track.id,
            uri: track.uri,
            name: track.name,
            artists: track.artists.map(a => a.name).join(', '),
            album: track.album.name,
            albumArt: track.album.images[0]?.url || null,
            albumArtSmall: track.album.images[2]?.url || track.album.images[0]?.url || null,
            durationMs: track.duration_ms,
            previewUrl: track.preview_url
        }));

        res.json({ tracks });

    } catch (error) {
        console.error('Error getting recommendations:', error);
        res.status(500).json({ error: 'Failed to get recommendations' });
    }
});

// Helper function to chunk array
function chunkArray(array, size) {
    const chunks = [];
    for (let i = 0; i < array.length; i += size) {
        chunks.push(array.slice(i, i + size));
    }
    return chunks;
}

module.exports = router;
