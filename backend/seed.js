// Run this once with: node seed.js
// It fills your database with sample tourist places so your API has data to return.

require('dotenv').config();
const mongoose = require('mongoose');
const Place = require('./models/Place');

const samplePlaces = [
  // ---------------- BANDARBAN ----------------
  {
    name: 'Nilgiri Hill',
    district: 'Bandarban',
    category: 'Nature',
    description: 'Famous for cloud-touching views, one of the highest points in Bangladesh.',
    latitude: 21.7833,
    longitude: 92.35,
    entryFee: 100,
  },
  {
    name: 'Boga Lake',
    district: 'Bandarban',
    category: 'Nature',
    description: 'A deep natural lake surrounded by hills, popular for trekking.',
    latitude: 21.75,
    longitude: 92.6167,
    entryFee: 50,
  },
  {
    name: 'Nafakhum Waterfall',
    district: 'Bandarban',
    category: 'Nature',
    description: 'The largest waterfall in Bangladesh, reached by boat and a scenic hike.',
    latitude: 21.8333,
    longitude: 92.5667,
    entryFee: 0,
  },
  {
    name: 'Chimbuk Hill',
    district: 'Bandarban',
    category: 'Nature',
    description: 'A scenic hill viewpoint along the Bandarban-Ruma road, popular for sunrise views.',
    latitude: 21.9333,
    longitude: 92.35,
    entryFee: 0,
  },
  {
    name: 'Buddha Dhatu Jadi (Golden Temple)',
    district: 'Bandarban',
    category: 'Cultural',
    description: 'The largest Buddhist temple in Bangladesh, housing a sacred relic of Buddha.',
    latitude: 22.2,
    longitude: 92.2167,
    entryFee: 20,
  },

  // ---------------- RANGAMATI ----------------
  {
    name: 'Kaptai Lake',
    district: 'Rangamati',
    category: 'Nature',
    description: 'The largest man-made lake in South Asia, great for boating.',
    latitude: 22.6,
    longitude: 92.2,
    entryFee: 0,
  },
  {
    name: 'Rangamati Tribal Museum',
    district: 'Rangamati',
    category: 'Cultural',
    description: 'Showcases the heritage and lifestyle of the indigenous hill communities.',
    latitude: 22.6508,
    longitude: 92.1736,
    entryFee: 20,
  },
  {
    name: 'Shuvolong Waterfall',
    district: 'Rangamati',
    category: 'Nature',
    description: 'A famous multi-tier waterfall reached by boat across Kaptai Lake.',
    latitude: 22.45,
    longitude: 92.3167,
    entryFee: 20,
  },
  {
    name: 'Rangamati Hanging Bridge (Jhula Bridge)',
    district: 'Rangamati',
    category: 'Adventure',
    description: 'An iconic suspension bridge over Kaptai Lake and a symbol of Rangamati.',
    latitude: 22.6333,
    longitude: 92.1833,
    entryFee: 10,
  },
  {
    name: 'Peda Ting Ting',
    district: 'Rangamati',
    category: 'Cultural',
    description: 'A small island restaurant on Kaptai Lake known for tribal-style food.',
    latitude: 22.6167,
    longitude: 92.2,
    entryFee: 0,
  },

  // ---------------- KHAGRACHHARI ----------------
  {
    name: 'Alutila Cave',
    district: 'Khagrachhari',
    category: 'Adventure',
    description: 'A natural cave you can explore with torches, thrilling for adventurers.',
    latitude: 23.1,
    longitude: 91.9667,
    entryFee: 30,
  },
  {
    name: 'Risang Waterfall',
    district: 'Khagrachhari',
    category: 'Nature',
    description: 'A scenic waterfall tucked inside the hills of Khagrachhari.',
    latitude: 23.0667,
    longitude: 91.95,
    entryFee: 20,
  },
  {
    name: 'Sajek Valley',
    district: 'Khagrachhari',
    category: 'Nature',
    description: 'Known as the "Queen of Hills," famous for its sea of clouds and sunrise views.',
    latitude: 23.3833,
    longitude: 92.2944,
    entryFee: 0,
  },
  {
    name: 'Tholbo Rangsha Waterfall',
    district: 'Khagrachhari',
    category: 'Nature',
    description: 'A lesser-known hidden waterfall popular among adventure travelers.',
    latitude: 23.05,
    longitude: 91.97,
    entryFee: 0,
  },
  {
    name: 'Dighinala Buddhist Temple',
    district: 'Khagrachhari',
    category: 'Cultural',
    description: 'A historic Buddhist temple reflecting the cultural heritage of the hill tracts.',
    latitude: 23.2667,
    longitude: 91.9833,
    entryFee: 0,
  },
];

const seedDatabase = async () => {
  try {
    await mongoose.connect(process.env.MONGO_URI);
    console.log('Connected to MongoDB for seeding...');

    await Place.deleteMany({});
    await Place.insertMany(samplePlaces);

    console.log(`✅ Seeded ${samplePlaces.length} places successfully.`);
    process.exit(0);
  } catch (err) {
    console.error('❌ Seeding failed:', err.message);
    process.exit(1);
  }
};

seedDatabase();