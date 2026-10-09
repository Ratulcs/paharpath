# PaharPath Backend

REST API backend for PaharPath - A Smart Travel Guide App for the Hill Districts of Bangladesh.

## Setup

1. Install dependencies:
   ```
   npm install
   ```

2. Copy `.env.example` to `.env` and fill in your MongoDB connection string:
   ```
   cp .env.example .env
   ```

3. Seed sample data (run once):
   ```
   node seed.js
   ```

4. Start the server:
   ```
   npm start
   ```
   Or for auto-restart during development:
   ```
   npm run dev
   ```

Server runs on `http://localhost:5000` by default.

## API Endpoints

### Places
- `GET /api/places` — list places (supports `?district=`, `?category=`, `?page=`, `?limit=`)
- `GET /api/places/:id` — get one place
- `POST /api/places` — create a place
- `PUT /api/places/:id` — update a place
- `DELETE /api/places/:id` — delete a place

### Auth
- `GET /api/auth/check-username/:username` — check if username is available
- `POST /api/auth/register` — register a new user
- `POST /api/auth/login` — login and get a JWT token

## Testing with Postman

Import these requests into Postman:
- `GET http://localhost:5000/api/places`
- `GET http://localhost:5000/api/places?district=Bandarban&page=1&limit=3`
- `POST http://localhost:5000/api/auth/register` with JSON body:
  ```json
  {
    "username": "rafiq123",
    "email": "rafiq@example.com",
    "phone": "01700000000",
    "password": "mypassword"
  }
  ```
