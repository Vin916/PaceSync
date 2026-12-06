const express = require('express');
const fs = require('fs');
const path = require('path');
const fetch = require('node-fetch');
const router = express.Router();

// Persist refresh tokens so backend restarts don't force a full re-login
const TOKEN_FILE = path.join(__dirname, '../../.tokens.json');

function loadTokenStore() {
    try {
        return new Map(Object.entries(JSON.parse(fs.readFileSync(TOKEN_FILE, 'utf8'))));
    } catch {
        return new Map();
    }
}

function saveTokenStore() {
    fs.writeFileSync(TOKEN_FILE, JSON.stringify(Object.fromEntries(tokenStore), null, 2));
}

// Key: Spotify user ID, Value: { accessToken, refreshToken, expiresAt }
const tokenStore = loadTokenStore();

// Spotify OAuth configuration
const SPOTIFY_AUTH_URL = 'https://accounts.spotify.com/authorize';
const SPOTIFY_TOKEN_URL = 'https://accounts.spotify.com/api/token';
const SPOTIFY_API_URL = 'https://api.spotify.com/v1';

// Required scopes for PaceSync
const SCOPES = [
    'playlist-modify-private',
    'playlist-modify-public',
    'user-read-private',
    'user-library-read',
    'playlist-read-private',
    'playlist-read-collaborative'
].join(' ');

/**
 * GET /auth/spotify/start
 * Initiates Spotify OAuth flow
 * Returns the authorization URL for the client to open
 */
router.get('/spotify/start', (req, res) => {
    const { SPOTIFY_CLIENT_ID, SPOTIFY_REDIRECT_URI } = process.env;

    if (!SPOTIFY_CLIENT_ID || !SPOTIFY_REDIRECT_URI) {
        return res.status(500).json({ 
            error: 'Server configuration error',
            message: 'Spotify credentials not configured'
        });
    }

    // Generate a random state for security
    const state = generateRandomString(16);

    const params = new URLSearchParams({
        response_type: 'code',
        client_id: SPOTIFY_CLIENT_ID,
        scope: SCOPES,
        redirect_uri: SPOTIFY_REDIRECT_URI,
        state: state
    });

    const authUrl = `${SPOTIFY_AUTH_URL}?${params.toString()}`;

    res.json({ 
        authUrl,
        state
    });
});

/**
 * GET /auth/spotify/callback
 * Handles OAuth callback from Spotify
 * Exchanges code for tokens and redirects to iOS app
 */
router.get('/spotify/callback', async (req, res) => {
    const { code, error, state } = req.query;
    const { SPOTIFY_CLIENT_ID, SPOTIFY_CLIENT_SECRET, SPOTIFY_REDIRECT_URI, IOS_APP_SCHEME } = process.env;

    if (error) {
        // Redirect to app with error
        const appUrl = `${IOS_APP_SCHEME || 'pacesync'}://auth/callback?error=${encodeURIComponent(error)}`;
        return res.redirect(appUrl);
    }

    if (!code) {
        return res.status(400).json({ error: 'No authorization code provided' });
    }

    try {
        // Exchange code for tokens
        const tokenResponse = await fetch(SPOTIFY_TOKEN_URL, {
            method: 'POST',
            headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
                'Authorization': 'Basic ' + Buffer.from(`${SPOTIFY_CLIENT_ID}:${SPOTIFY_CLIENT_SECRET}`).toString('base64')
            },
            body: new URLSearchParams({
                grant_type: 'authorization_code',
                code: code,
                redirect_uri: SPOTIFY_REDIRECT_URI
            })
        });

        if (!tokenResponse.ok) {
            const errorData = await tokenResponse.json();
            console.error('Token exchange failed:', errorData);
            const appUrl = `${IOS_APP_SCHEME || 'pacesync'}://auth/callback?error=token_exchange_failed`;
            return res.redirect(appUrl);
        }

        const tokens = await tokenResponse.json();
        const { access_token, refresh_token, expires_in } = tokens;

        // Get user info to use as key
        const userResponse = await fetch(`${SPOTIFY_API_URL}/me`, {
            headers: { 'Authorization': `Bearer ${access_token}` }
        });

        if (!userResponse.ok) {
            const appUrl = `${IOS_APP_SCHEME || 'pacesync'}://auth/callback?error=user_fetch_failed`;
            return res.redirect(appUrl);
        }

        const user = await userResponse.json();

        // Store tokens server-side
        const expiresAt = Date.now() + (expires_in * 1000);
        tokenStore.set(user.id, {
            accessToken: access_token,
            refreshToken: refresh_token,
            expiresAt: expiresAt
        });
        saveTokenStore();

        console.log(`✅ User ${user.display_name} (${user.id}) authenticated successfully`);

        // Redirect to iOS app with access token
        // The iOS app will use this token for subsequent API calls
        let appUrl = `${IOS_APP_SCHEME || 'pacesync'}://auth/callback?access_token=${encodeURIComponent(access_token)}&user_id=${encodeURIComponent(user.id)}&display_name=${encodeURIComponent(user.display_name || '')}`;
        if (refresh_token) {
            appUrl += `&refresh_token=${encodeURIComponent(refresh_token)}`;
        }
        
        res.redirect(appUrl);

    } catch (error) {
        console.error('OAuth callback error:', error);
        const appUrl = `${IOS_APP_SCHEME || 'pacesync'}://auth/callback?error=server_error`;
        res.redirect(appUrl);
    }
});

/**
 * GET /me
 * Returns current user info
 * Requires Authorization header with Bearer token
 */
router.get('/me', async (req, res) => {
    const authHeader = req.headers.authorization;

    if (!authHeader || !authHeader.startsWith('Bearer ')) {
        return res.status(401).json({ error: 'No authorization token provided' });
    }

    const accessToken = authHeader.substring(7);

    try {
        const response = await fetch(`${SPOTIFY_API_URL}/me`, {
            headers: { 'Authorization': `Bearer ${accessToken}` }
        });

        if (!response.ok) {
            if (response.status === 401) {
                return res.status(401).json({ error: 'Token expired or invalid' });
            }
            return res.status(response.status).json({ error: 'Failed to fetch user info' });
        }

        const user = await response.json();

        res.json({
            id: user.id,
            displayName: user.display_name,
            email: user.email,
            country: user.country,
            product: user.product, // premium, free, etc.
            images: user.images
        });

    } catch (error) {
        console.error('Error fetching user:', error);
        res.status(500).json({ error: 'Failed to fetch user info' });
    }
});

/**
 * POST /auth/refresh
 * Refreshes an expired access token
 * Body: { userId: string }
 */
router.post('/refresh', async (req, res) => {
    const { userId, refreshToken: bodyRefreshToken } = req.body;
    const { SPOTIFY_CLIENT_ID, SPOTIFY_CLIENT_SECRET } = process.env;

    const storedTokens = userId ? tokenStore.get(userId) : null;
    const refreshToken = bodyRefreshToken || storedTokens?.refreshToken;

    if (!refreshToken) {
        return res.status(401).json({ error: 'No refresh token found. Please re-authenticate.' });
    }

    try {
        const response = await fetch(SPOTIFY_TOKEN_URL, {
            method: 'POST',
            headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
                'Authorization': 'Basic ' + Buffer.from(`${SPOTIFY_CLIENT_ID}:${SPOTIFY_CLIENT_SECRET}`).toString('base64')
            },
            body: new URLSearchParams({
                grant_type: 'refresh_token',
                refresh_token: refreshToken
            })
        });

        if (!response.ok) {
            const errorData = await response.json();
            console.error('Token refresh failed:', errorData);
            return res.status(401).json({ error: 'Failed to refresh token' });
        }

        const tokens = await response.json();
        const { access_token, refresh_token, expires_in } = tokens;
        const nextRefreshToken = refresh_token || refreshToken;

        if (userId) {
            tokenStore.set(userId, {
                accessToken: access_token,
                refreshToken: nextRefreshToken,
                expiresAt: Date.now() + (expires_in * 1000)
            });
            saveTokenStore();
        }

        res.json({
            accessToken: access_token,
            refreshToken: nextRefreshToken,
            expiresIn: expires_in
        });

    } catch (error) {
        console.error('Error refreshing token:', error);
        res.status(500).json({ error: 'Failed to refresh token' });
    }
});

// Helper function to generate random string
function generateRandomString(length) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    let result = '';
    for (let i = 0; i < length; i++) {
        result += chars.charAt(Math.floor(Math.random() * chars.length));
    }
    return result;
}

module.exports = router;
