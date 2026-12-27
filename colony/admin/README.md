# Maneeo Colony office website

    npm install
    cp .env.example .env.local   # fill in Firebase, or set VITE_DEV_LOGIN=1
    npm run dev                  # http://localhost:5173, /api goes to localhost:8082
    npm run check                # types, lint, tests
    npm run build                # writes dist/

`VITE_DEV_LOGIN` works only with `npm run dev`. The build ignores it and fails if the
development login is found in `dist/`.
