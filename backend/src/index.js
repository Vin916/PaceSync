require('dotenv').config();
const express = require('express');
const cors = require('cors');
const authRoutes = require('./routes/auth');
const spotifyRoutes = require('./routes/spotify');

const app = express();
const PORT = process.env.PORT || 3000;

// Middleware
app.use(cors());
app.use(express.json());

// Request logging
app.use((req, res, next) => {
    console.log(`${new Date().toISOString()} - ${req.method} ${req.path}`);
    next();
});

// Routes
app.use('/auth', authRoutes);
app.use('/spotify', spotifyRoutes);

// Health check
app.get('/health', (req, res) => {
    res.json({ status: 'ok', timestamp: new Date().toISOString() });
});

// Root endpoint
app.get('/', (req, res) => {
    res.json({
        name: 'PaceSync API',
        version: '1.0.0',
        endpoints: {
            auth: {
                'GET /auth/spotify/start': 'Start Spotify OAuth flow',
                'GET /auth/spotify/callback': 'OAuth callback handler',
                'GET /me': 'Get current user info (requires Authorization header)'
            },
            spotify: {
                'GET /spotify/search?q=query': 'Search for tracks',
                'POST /spotify/create-playlist': 'Create a playlist with tracks'
            }
        }
    });
});

// Error handling middleware
app.use((err, req, res, next) => {
    console.error('Error:', err);
    res.status(500).json({ 
        error: 'Internal server error',
        message: process.env.NODE_ENV === 'development' ? err.message : undefined
    });
});

// 404 handler
app.use((req, res) => {
    res.status(404).json({ error: 'Not found' });
});

app.listen(PORT, () => {
    console.log(`🏃 PaceSync Backend running on http://localhost:${PORT}`);
    console.log(`📱 iOS app scheme: ${process.env.IOS_APP_SCHEME || 'pacesync'}`);
});
