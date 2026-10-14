require('dotenv').config();
const express = require('express');
const cors = require('cors');
const connectDB = require('./config/db');

const placesRoutes = require('./routes/places');
const authRoutes = require('./routes/auth');

const app = express();

app.use(cors());
app.use(express.json());

// Connect to MongoDB
connectDB();

// Health check route
app.get('/', (req, res) => {
  res.json({ message: 'PaharPath API is running 🏔️' });
});

// Routes
app.use('/api/places', placesRoutes);
app.use('/api/auth', authRoutes);

const PORT = process.env.PORT || 5000;
app.listen(PORT, () => {
  console.log(`🚀 Server running on http://localhost:${PORT}`);
});
