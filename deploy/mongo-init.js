// Runs once, when the database is first created. The app gets a login that can
// only touch its own database.
db.getSiblingDB('humdono').createUser({ user: 'humdono_app', pwd: process.env.MONGO_APP_PASSWORD, roles: [{ role: 'readWrite', db: 'humdono' }] });
