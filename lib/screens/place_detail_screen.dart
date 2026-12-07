import 'package:flutter/material.dart';

import '../models/place_model.dart';

class PlaceDetailScreen extends StatelessWidget {
  const PlaceDetailScreen({super.key, required this.place});

  final PlaceModel place;

  @override
  Widget build(BuildContext context) {
    final fee = place.entryFee == null
        ? 'Not listed'
        : place.entryFee == 0
        ? 'Free'
        : '৳${place.entryFee}';

    return Scaffold(
      appBar: AppBar(
        title: Hero(
          tag: 'map-place-${place.district}-${place.name}',
          child: Material(
            type: MaterialType.transparency,
            child: Text(place.name),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(place.name, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          _DetailRow(label: 'District', value: place.district),
          _DetailRow(label: 'Type', value: place.category),
          _DetailRow(label: 'Entry fee', value: fee),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(value),
    );
  }
}
