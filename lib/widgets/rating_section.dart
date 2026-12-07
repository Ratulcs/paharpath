import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:provider/provider.dart';

import '../providers/rating_provider.dart';

const Color _ratingGreen = Color(0xFF1F5E3B);

class RatingSection extends StatelessWidget {
  final String placeName;

  const RatingSection({super.key, required this.placeName});

  @override
  Widget build(BuildContext context) {
    return _PlaceDocumentLookup(placeName: placeName);
  }
}

class _PlaceDocumentLookup extends StatefulWidget {
  final String placeName;

  const _PlaceDocumentLookup({required this.placeName});

  @override
  State<_PlaceDocumentLookup> createState() => _PlaceDocumentLookupState();
}

class _PlaceDocumentLookupState extends State<_PlaceDocumentLookup> {
  late Future<QueryDocumentSnapshot<Map<String, dynamic>>> _placeDocument;

  @override
  void initState() {
    super.initState();
    _placeDocument = _findPlaceDocument();
  }

  @override
  void didUpdateWidget(covariant _PlaceDocumentLookup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.placeName != widget.placeName) {
      _placeDocument = _findPlaceDocument();
    }
  }

  Future<QueryDocumentSnapshot<Map<String, dynamic>>>
  _findPlaceDocument() async {
    if (widget.placeName.trim().isEmpty) {
      throw StateError('The place name is empty.');
    }

    final matches = await FirebaseFirestore.instance
        .collection('places')
        .where('name', isEqualTo: widget.placeName)
        .limit(2)
        .get();
    if (matches.docs.isEmpty) {
      throw StateError(
        'No Firestore place document matches "${widget.placeName}".',
      );
    }
    if (matches.docs.length > 1) {
      throw StateError(
        'More than one Firestore place document matches '
        '"${widget.placeName}".',
      );
    }
    return matches.docs.single;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<QueryDocumentSnapshot<Map<String, dynamic>>>(
      future: _placeDocument,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Card(
            margin: const EdgeInsets.all(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Rating unavailable: ${snapshot.error}'),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Card(
            margin: EdgeInsets.all(12),
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: CircularProgressIndicator(color: _ratingGreen),
              ),
            ),
          );
        }

        return ChangeNotifierProvider(
          create: (_) => RatingProvider(),
          child: _RatingSectionBody(placeId: snapshot.data!.id),
        );
      },
    );
  }
}

class _RatingSectionBody extends StatefulWidget {
  final String placeId;

  const _RatingSectionBody({required this.placeId});

  @override
  State<_RatingSectionBody> createState() => _RatingSectionBodyState();
}

class _RatingSectionBodyState extends State<_RatingSectionBody> {
  final TextEditingController _commentController = TextEditingController();
  int _reviewLimit = 10;
  int _stars = 0;
  bool _editing = false;

  DocumentReference<Map<String, dynamic>> get _place =>
      FirebaseFirestore.instance.collection('places').doc(widget.placeId);

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  void _showError(BuildContext context, FirebaseException error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Rating could not be saved: ${error.code}')),
    );
  }

  Future<void> _submitRating(BuildContext context, User user) async {
    if (_stars < 1 || _stars > 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a rating from 1 to 5 stars.')),
      );
      return;
    }

    final provider = context.read<RatingProvider>();
    final userName = user.displayName?.trim();
    try {
      await provider.saveRating(
        placeId: widget.placeId,
        uid: user.uid,
        displayName: userName == null || userName.isEmpty
            ? user.email ?? 'Traveler'
            : userName,
        stars: _stars,
        review: _commentController.text,
      );
      if (!context.mounted) return;
      setState(() => _editing = false);
    } on FirebaseException catch (error) {
      if (!context.mounted) return;
      _showError(context, error);
    }
  }

  Future<void> _removeRating(BuildContext context, User user) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove your rating?'),
        content: const Text('Your review and its stars will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!context.mounted || shouldDelete != true) return;

    try {
      await context.read<RatingProvider>().deleteRating(
        placeId: widget.placeId,
        uid: user.uid,
      );
      if (!context.mounted) return;
      setState(() {
        _editing = false;
        _stars = 0;
        _commentController.clear();
      });
    } on FirebaseException catch (error) {
      if (!context.mounted) return;
      _showError(context, error);
    }
  }

  Widget _ratingBar({required double initialRating, required bool enabled}) {
    return RatingBar.builder(
      initialRating: initialRating,
      minRating: 1,
      allowHalfRating: false,
      itemCount: 5,
      itemPadding: const EdgeInsets.symmetric(horizontal: 2),
      itemBuilder: (_, _) => const Icon(Icons.star, color: _ratingGreen),
      onRatingUpdate: enabled
          ? (value) => setState(() => _stars = value.toInt())
          : (_) {},
      ignoreGestures: !enabled,
    );
  }

  Widget _buildRatingForm(
    BuildContext context,
    User user, {
    Map<String, dynamic>? existingRating,
  }) {
    final provider = context.watch<RatingProvider>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ratingBar(initialRating: _stars.toDouble(), enabled: true),
        const SizedBox(height: 8),
        TextField(
          controller: _commentController,
          maxLength: 300,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Optional comment',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _ratingGreen),
              onPressed: provider.isBusy
                  ? null
                  : () => _submitRating(context, user),
              child: Text(
                existingRating == null ? 'Submit rating' : 'Save changes',
              ),
            ),
            if (existingRating != null)
              TextButton(
                onPressed: provider.isBusy
                    ? null
                    : () => setState(() => _editing = false),
                child: const Text('Cancel'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildCurrentRating(
    BuildContext context,
    User user,
    Map<String, dynamic> rating,
  ) {
    final stars = rating['stars'] is num
        ? (rating['stars'] as num).toDouble()
        : 0.0;
    final review = rating['review'] is String
        ? rating['review'] as String
        : rating['comment'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _ratingBar(initialRating: stars, enabled: false),
            const SizedBox(width: 8),
            Text('${stars.toInt()}/5'),
          ],
        ),
        if (review is String && review.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(review),
        ],
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: () {
                setState(() {
                  _stars = stars.toInt();
                  _commentController.text = review is String ? review : '';
                  _editing = true;
                });
              },
              child: const Text('Edit'),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
              onPressed: () => _removeRating(context, user),
              child: const Text('Remove'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildReviewList() {
    final query = _place
        .collection('ratings')
        .orderBy('createdAt', descending: true)
        .limit(_reviewLimit);

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: query.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text('Could not load reviews: ${snapshot.error}');
        }
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final reviews = snapshot.data!.docs;
        if (reviews.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No reviews yet'),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: reviews.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final review = reviews[index].data();
                  final stars = review['stars'] is num
                      ? (review['stars'] as num).toDouble().clamp(0, 5)
                      : 0.0;
                  final userName = review['displayName'] is String
                      ? review['displayName'] as String
                      : review['userName'] is String
                      ? review['userName'] as String
                      : 'Traveler';
                  final comment = review['review'] is String
                      ? review['review'] as String
                      : review['comment'];

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          userName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            RatingBarIndicator(
                              rating: stars.toDouble(),
                              itemCount: 5,
                              itemSize: 16,
                              itemBuilder: (_, _) =>
                                  const Icon(Icons.star, color: _ratingGreen),
                            ),
                            const SizedBox(width: 6),
                            Text('${stars.toInt()}/5'),
                          ],
                        ),
                        if (comment is String && comment.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(comment),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
            if (reviews.length == _reviewLimit)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: _ratingGreen),
                  onPressed: () => setState(() => _reviewLimit += 10),
                  child: const Text('Load more'),
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 300),
      child: Card(
        margin: const EdgeInsets.all(12),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Text(
                    'Ratings & reviews',
                    style: TextStyle(
                      color: _ratingGreen,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 12),
                  StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                    stream: _place.snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Text('Rating unavailable');
                      }
                      final data = snapshot.data?.data();
                      final average = data?['averageRating'] is num
                          ? (data!['averageRating'] as num).toDouble()
                          : 0.0;
                      final count = data?['ratingCount'] is num
                          ? (data!['ratingCount'] as num).toInt()
                          : 0;
                      return Row(
                        children: [
                          const Icon(Icons.star, color: _ratingGreen, size: 18),
                          const SizedBox(width: 3),
                          Text(
                            '${average.toStringAsFixed(1)} ($count)',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (user == null)
                const Text('Log in to leave a rating.')
              else
                StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  stream: _place
                      .collection('ratings')
                      .doc(user.uid)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Text(
                        'Could not load your rating: ${snapshot.error}',
                      );
                    }
                    if (!snapshot.hasData) {
                      return const LinearProgressIndicator(color: _ratingGreen);
                    }
                    final existingRating = snapshot.data!.data();
                    if (existingRating != null && !_editing) {
                      return _buildCurrentRating(context, user, existingRating);
                    }
                    return _buildRatingForm(
                      context,
                      user,
                      existingRating: existingRating,
                    );
                  },
                ),
              const Divider(height: 24),
              const Text(
                'Reviews',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              _buildReviewList(),
            ],
          ),
        ),
      ),
    );
  }
}
