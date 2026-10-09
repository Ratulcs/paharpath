const mongoose = require('mongoose');

const placeSchema = new mongoose.Schema(
  {
    name: { type: String, required: true },
    district: {
      type: String,
      required: true,
      enum: ['Bandarban', 'Rangamati', 'Khagrachhari'],
    },
    category: {
      type: String,
      required: true,
      enum: ['Nature', 'Historical', 'Cultural', 'Adventure'],
    },
    description: { type: String, default: '' },
    latitude: { type: Number },
    longitude: { type: Number },
    entryFee: { type: Number, default: 0 },
    imageUrl: { type: String, default: '' },
  },
  { timestamps: true }
);

module.exports = mongoose.model('Place', placeSchema);
