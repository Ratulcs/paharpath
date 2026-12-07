import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

class RatingProvider extends ChangeNotifier {
  final FirebaseFirestore _firestore;
  bool _isBusy = false;
  bool _isDisposed = false;

  RatingProvider({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  bool get isBusy => _isBusy;

  Future<void> saveRating({
    required String placeId,
    required String uid,
    required String displayName,
    required int stars,
    required String review,
  }) async {
    if (stars < 1 || stars > 5) {
      throw RangeError.range(stars, 1, 5, 'stars');
    }
    if (review.length > 300) {
      throw ArgumentError.value(
        review,
        'review',
        'Must be at most 300 characters',
      );
    }
    if (_isBusy) return;

    _setBusy(true);
    try {
      final place = _firestore.collection('places').doc(placeId);
      final rating = place.collection('ratings').doc(uid);

      await _firestore.runTransaction((transaction) async {
        final oldRating = await transaction.get(rating);
        final placeSnapshot = await transaction.get(place);
        if (!placeSnapshot.exists) {
          throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'not-found',
            message: 'The place record does not exist.',
          );
        }

        final placeData = placeSnapshot.data()!;
        final oldData = oldRating.data();
        final oldStars = oldData?['stars'] is num
            ? (oldData!['stars'] as num).toInt()
            : 0;
        final ratingSum = (placeData['ratingSum'] as num?)?.toInt() ?? 0;
        final ratingCount = (placeData['ratingCount'] as num?)?.toInt() ?? 0;
        final nextSum = ratingSum - oldStars + stars;
        final nextCount = ratingCount + (oldRating.exists ? 0 : 1);
        final trimmedReview = review.trim();

        transaction.set(rating, {
          'uid': uid,
          'stars': stars,
          'displayName': displayName,
          'review': trimmedReview,
          'createdAt': oldData?['createdAt'] ?? FieldValue.serverTimestamp(),
        });
        transaction.update(place, {
          'ratingSum': nextSum,
          'ratingCount': nextCount,
          'averageRating': nextSum / nextCount,
        });
      });
    } finally {
      _setBusy(false);
    }
  }

  Future<void> deleteRating({
    required String placeId,
    required String uid,
  }) async {
    if (_isBusy) return;

    _setBusy(true);
    try {
      final place = _firestore.collection('places').doc(placeId);
      final rating = place.collection('ratings').doc(uid);

      await _firestore.runTransaction((transaction) async {
        final oldRating = await transaction.get(rating);
        if (!oldRating.exists) return;

        final placeSnapshot = await transaction.get(place);
        if (!placeSnapshot.exists) {
          throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'not-found',
            message: 'The place record does not exist.',
          );
        }

        final oldData = oldRating.data()!;
        final oldStars = oldData['stars'];
        if (oldStars is! num) {
          throw FirebaseException(
            plugin: 'cloud_firestore',
            code: 'invalid-rating',
            message: 'The saved rating has an invalid star value.',
          );
        }

        final placeData = placeSnapshot.data()!;
        final ratingSum = (placeData['ratingSum'] as num?)?.toInt() ?? 0;
        final ratingCount = (placeData['ratingCount'] as num?)?.toInt() ?? 0;
        final nextSum = ratingSum - oldStars.toInt();
        final nextCount = ratingCount - 1;

        transaction.delete(rating);
        transaction.update(place, {
          'ratingSum': nextSum,
          'ratingCount': nextCount,
          'averageRating': nextCount == 0 ? 0.0 : nextSum / nextCount,
        });
      });
    } finally {
      _setBusy(false);
    }
  }

  void _setBusy(bool value) {
    _isBusy = value;
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
