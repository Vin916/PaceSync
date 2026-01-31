# PaceSync 🏃

**Music that matches your stride** - A SwiftUI iOS app that helps runners build Spotify playlists matched to their running pace.

## Overview

PaceSync is an MVP iOS app that allows runners to:
1. Choose their run type (Easy, Steady, Workout)
2. Enter their target pace (min/mile)
3. Get recommended BPM ranges based on their pace
4. Search for songs and create Spotify playlists

## Features

- **Run Type Selection**: Choose between Easy, Steady, and Workout runs
- **Pace-to-BPM Conversion**: Automatic BPM recommendations based on running pace
- **Spotify Integration**: Search tracks and create playlists directly in Spotify
- **Beautiful Dark UI**: Modern SwiftUI interface optimized for runners

## Tech Stack

### iOS App
- Swift 5.9+
- SwiftUI
- iOS 17.0+
- ASWebAuthenticationSession for OAuth
- Keychain for secure token storage
- URLSession async/await networking

### Backend
- Node.js 18+
- Express.js
- Spotify Web API

---

## Setup Instructions

### Prerequisites

- macOS with Xcode 15.0+
- Node.js 18+ and npm
- A Spotify account (free or premium)
- An iPhone or iOS Simulator

---

## Step 1: Create Spotify Developer App

1. Go to [Spotify Developer Dashboard](https://developer.spotify.com/dashboard)
2. Log in with your Spotify account
3. Click **"Create App"**
4. Fill in the app details:
   - **App Name**: `PaceSync`
   - **App Description**: `Music playlist builder for runners`
   - **Website**: `http://localhost:3000` (or leave blank)
   - **Redirect URI**: `http://localhost:3000/auth/spotify/callback`
   - Check the checkbox to agree to terms
5. Click **"Save"**
6. In your app's dashboard, click **"Settings"**
7. Copy your **Client ID** and **Client Secret**

### Important: Configure Redirect URIs

In your Spotify app settings, make sure you have these redirect URIs:
```
http://localhost:3000/auth/spotify/callback
```

---

## Step 2: Setup Backend Server

### 2.1 Navigate to backend directory

```bash
cd PaceSync/backend
```

### 2.2 Install dependencies

```bash
npm install
```

### 2.3 Create environment file

Create a `.env` file in the `backend` directory:

```bash
# Copy from example
cp env.example.txt .env
```

Edit `.env` with your Spotify credentials:

```env
# Spotify API Credentials
SPOTIFY_CLIENT_ID=your_client_id_here
SPOTIFY_CLIENT_SECRET=your_client_secret_here

# Redirect URI - must match Spotify Dashboard
SPOTIFY_REDIRECT_URI=http://localhost:3000/auth/spotify/callback

# Server Configuration
PORT=3000

# iOS App Custom URL Scheme
IOS_APP_SCHEME=pacesync
```

### 2.4 Start the backend server

```bash
npm run dev
```

You should see:
```
🏃 PaceSync Backend running on http://localhost:3000
📱 iOS app scheme: pacesync
```

### 2.5 Verify backend is running

Open your browser and go to: `http://localhost:3000`

You should see the API documentation JSON.

---

## Step 3: Setup iOS App

### 3.1 Open the Xcode project

```bash
cd PaceSync/ios/PaceSync
open PaceSync.xcodeproj
```

Or manually open Xcode and navigate to:
```
PaceSync/ios/PaceSync/PaceSync.xcodeproj
```

### 3.2 Configure Signing

1. Select the **PaceSync** target in Xcode
2. Go to **Signing & Capabilities** tab
3. Select your **Team** (Personal Team is fine for development)
4. Xcode will automatically manage signing

### 3.3 Verify Backend URL (if not using localhost)

If you're running the backend on a different machine or port, update the URL in:

**File**: `PaceSync/Services/AuthManager.swift`
```swift
static let backendURL = "http://localhost:3000"  // Change if needed
```

**Note**: For testing on a real device, you'll need to use your computer's local IP address instead of `localhost`. Find your IP with:
```bash
ipconfig getifaddr en0  # macOS
```

Then update to something like:
```swift
static let backendURL = "http://192.168.1.100:3000"
```

### 3.4 Build and Run

1. Select your target device (iPhone Simulator or real device)
2. Press **Cmd + R** or click the Play button
3. The app should build and launch

---

## Step 4: Testing the App

### Test Flow

1. **Launch the app** - You'll see the Onboarding screen
2. **Tap "Connect with Spotify"** - This opens the Spotify login page
3. **Log in to Spotify** - Enter your Spotify credentials
4. **Authorize the app** - Grant PaceSync the requested permissions
5. **Return to the app** - You'll be redirected back to PaceSync
6. **Select a run type** - Tap Easy, Steady, or Workout
7. **Set your pace** - Use the picker to select min/mile
8. **View BPM recommendation** - The app shows the target BPM range
9. **Search for songs** - Tap "Build Playlist" and search for tracks
10. **Select songs** - Tap tracks to add them to your selection
11. **Create playlist** - Tap "Create" to make a Spotify playlist
12. **Open in Spotify** - The playlist is now in your Spotify library!

### Testing Checklist

- [ ] App launches without crashes
- [ ] Onboarding screen displays correctly
- [ ] "Connect with Spotify" opens browser/auth sheet
- [ ] Spotify login works
- [ ] OAuth redirect returns to app
- [ ] Home screen shows user greeting
- [ ] Run type cards are tappable (except Custom)
- [ ] Custom Pace shows "Coming Soon"
- [ ] Pace picker works (5-15 min range)
- [ ] BPM recommendation updates based on pace
- [ ] Song search returns results
- [ ] Track selection works (multi-select)
- [ ] Playlist creation succeeds
- [ ] Playlist appears in Spotify

### Testing on Real iPhone

To test on a physical iPhone:

1. **Connect iPhone** via USB
2. **Trust the computer** on your iPhone if prompted
3. **Select your iPhone** as the run destination in Xcode
4. **Update backend URL** to your computer's local IP (not localhost)
5. **Ensure iPhone and Mac are on the same WiFi network**
6. **Build and run** (Cmd + R)

### Common Issues

#### "Cannot connect to localhost"
- If testing on a real device, use your Mac's local IP address instead of `localhost`
- Make sure your Mac's firewall allows incoming connections on port 3000

#### "Token expired"
- Log out from the Profile sheet and log in again
- Check that the backend server is still running

#### "Search not working"
- Verify the backend server is running
- Check the terminal for error messages
- Verify your Spotify API credentials are correct

#### "Playlist not created"
- Make sure you've selected at least one track
- Check that your Spotify account has playlist creation permissions

---

## API Endpoints Reference

### Authentication

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/auth/spotify/start` | GET | Get Spotify OAuth URL |
| `/auth/spotify/callback` | GET | OAuth callback handler |
| `/me` | GET | Get current user info |
| `/auth/refresh` | POST | Refresh expired token |

### Spotify

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/spotify/search?q=` | GET | Search for tracks |
| `/spotify/create-playlist` | POST | Create playlist with tracks |
| `/spotify/recommendations` | GET | Get track recommendations |

### Example: Create Playlist

```bash
curl -X POST http://localhost:3000/spotify/create-playlist \
  -H "Authorization: Bearer YOUR_ACCESS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "PaceSync – Easy – 9:00/mi",
    "trackUris": ["spotify:track:xxx", "spotify:track:yyy"],
    "description": "Created with PaceSync"
  }'
```

---

## Pace to BPM Correlation Chart

| Pace (min/mile) | BPM Range |
|-----------------|-----------|
| 7:00 | 180–190 |
| 8:00 | 170–175 |
| 8:30 | 164–170 |
| 9:00 | ~160 |
| 10:00 | ~150 |
| 11:00 | 140–145 |
| 12:00 | 135–140 |

Paces between these values are smoothly interpolated.

---

## Project Structure

```
PaceSync/
├── README.md
├── backend/
│   ├── package.json
│   ├── env.example.txt
│   └── src/
│       ├── index.js          # Express server entry point
│       └── routes/
│           ├── auth.js       # Spotify OAuth endpoints
│           └── spotify.js    # Search & playlist endpoints
│
└── ios/
    └── PaceSync/
        ├── PaceSync.xcodeproj/
        └── PaceSync/
            ├── PaceSyncApp.swift      # App entry point
            ├── Info.plist             # App configuration
            ├── Models/
            │   ├── Track.swift        # Track data model
            │   └── RunType.swift      # Run type enum
            ├── Services/
            │   ├── AuthManager.swift  # OAuth handling
            │   └── APIService.swift   # API client
            ├── Views/
            │   ├── OnboardingView.swift
            │   ├── HomeView.swift
            │   ├── PaceInputView.swift
            │   └── SongPickerView.swift
            ├── Utilities/
            │   ├── KeychainHelper.swift
            │   └── BPMCalculator.swift
            └── Resources/
                └── Assets.xcassets/
```

---

## Spotify Scopes Used

- `playlist-modify-private` - Create private playlists
- `playlist-modify-public` - Create public playlists
- `user-read-private` - Read user profile info

---

## Future Enhancements (Not in MVP)

- Custom Pace run type
- Live GPS tracking during runs
- Real-time BPM switching based on pace changes
- Spotify track recommendations by BPM
- Workout history and analytics
- Apple Watch companion app

---

## Troubleshooting

### Backend Issues

**Server won't start:**
```bash
# Check Node version
node --version  # Should be 18+

# Clear node_modules and reinstall
rm -rf node_modules
npm install
```

**Spotify auth failing:**
- Verify your Client ID and Secret in `.env`
- Check that redirect URI matches exactly in Spotify Dashboard
- Look for errors in the terminal output

### iOS Issues

**Build errors:**
- Clean build folder: Cmd + Shift + K
- Delete derived data: `rm -rf ~/Library/Developer/Xcode/DerivedData`
- Close and reopen Xcode

**OAuth not redirecting:**
- Verify the URL scheme `pacesync` is in Info.plist
- Check that the backend is running and accessible

**Network errors on device:**
- Use your Mac's IP address, not `localhost`
- Ensure both devices are on the same network
- Check Mac firewall settings

---

## License

This project is for educational purposes. Please respect Spotify's terms of service when using their API.

---

## Support

For issues or questions, please check the troubleshooting section above or review the code comments for implementation details.

Happy running! 🏃‍♂️🎵
