import { useEffect, useMemo, useState } from 'react';
import { onAuthStateChanged, signInWithEmailAndPassword, signOut } from 'firebase/auth';
import {
  collection,
  doc,
  getDoc,
  onSnapshot,
  runTransaction,
} from 'firebase/firestore';
import { auth, db, isFirebaseConfigured } from './firebase.js';

const PAGE_SIZE = 10;

function getErrorMessage(error) {
  if (error?.code === 'auth/invalid-credential' || error?.code === 'auth/wrong-password') {
    return 'That email and password combination was not recognized.';
  }
  if (error?.code === 'auth/too-many-requests') {
    return 'Too many attempts. Please wait a moment and try again.';
  }
  return error?.message || 'Something went wrong. Please try again.';
}

function placeName(place) {
  return place.name || place.title || place.placeName || 'Untitled place';
}

function placeAverage(place) {
  const stored = Number(place.averageRating);
  if (Number.isFinite(stored)) return stored;
  const count = Number(place.ratingCount) || 0;
  return count ? (Number(place.ratingSum) || 0) / count : 0;
}

function ratingOf(review) {
  const value = Number(review.stars ?? review.rating);
  return Number.isInteger(value) && value >= 1 && value <= 5 ? value : null;
}

function reviewText(review) {
  return review.review || review.comment || review.text || '';
}

function reviewerName(review) {
  return review.displayName || review.userName || review.name || review.uid || 'Visitor';
}

function formatDate(value) {
  if (!value) return 'Date unavailable';
  const date = typeof value.toDate === 'function' ? value.toDate() : new Date(value);
  return Number.isNaN(date.getTime())
    ? 'Date unavailable'
    : new Intl.DateTimeFormat(undefined, { dateStyle: 'medium' }).format(date);
}

function Stars({ value }) {
  const rounded = Math.round(Number(value) || 0);
  return (
    <span className="stars" aria-label={`${rounded} out of 5 stars`}>
      {'★'.repeat(rounded)}<span className="stars__muted">{'★'.repeat(5 - rounded)}</span>
    </span>
  );
}

function Brand({ compact = false }) {
  return (
    <div className={`brand${compact ? ' brand--compact' : ''}`}>
      <span className="brand__mark" aria-hidden="true">P</span>
      <span className="brand__name">PaharPath</span>
      {!compact && <span className="brand__tag">ADMIN CONSOLE</span>}
    </div>
  );
}

function Login({ onLogin, error, busy }) {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const submit = (event) => {
    event.preventDefault();
    onLogin(email.trim(), password);
  };

  return (
    <main className="login-shell">
      <section className="login-card" aria-labelledby="login-title">
        <Brand />
        <div className="login-card__intro">
          <span className="eyebrow">WELCOME BACK</span>
          <h1 id="login-title">Sign in to your dashboard</h1>
          <p>Manage places and keep community reviews helpful.</p>
        </div>
        <form className="login-form" onSubmit={submit}>
          <label htmlFor="email">Email address</label>
          <input
            id="email"
            type="email"
            autoComplete="username"
            placeholder="you@example.com"
            value={email}
            onChange={(event) => setEmail(event.target.value)}
            required
          />
          <label htmlFor="password">Password</label>
          <input
            id="password"
            type="password"
            autoComplete="current-password"
            placeholder="Enter your password"
            value={password}
            onChange={(event) => setPassword(event.target.value)}
            required
          />
          {error && <p className="form-error" role="alert">{error}</p>}
          <button className="button button--primary login-form__submit" disabled={busy}>
            {busy ? 'Signing in…' : 'Sign in'}
            {!busy && <span aria-hidden="true">→</span>}
          </button>
        </form>
        <p className="login-card__secure"><span aria-hidden="true">●</span> Secure administrator access</p>
      </section>
      <aside className="login-art" aria-label="Explore the mountains">
        <div className="login-art__sun" />
        <div className="login-art__mountain login-art__mountain--back" />
        <div className="login-art__mountain login-art__mountain--front" />
        <div className="login-art__caption">
          <span>FOR THE LOVE OF THE HILLS</span>
          <p>Every great journey<br />starts with a place.</p>
          <span className="login-art__line" />
        </div>
        <span className="login-art__coordinates">22° 21′ N &nbsp; 91° 49′ E</span>
      </aside>
    </main>
  );
}

function Distribution({ reviews }) {
  const counts = [5, 4, 3, 2, 1].map((rating) =>
    reviews.filter((review) => ratingOf(review) === rating).length,
  );
  const max = Math.max(...counts, 1);
  const total = counts.reduce((sum, count) => sum + count, 0);

  return (
    <section className="panel distribution" aria-labelledby="distribution-title">
      <div className="panel__heading">
        <div>
          <span className="eyebrow">VISITOR FEEDBACK</span>
          <h2 id="distribution-title">Rating distribution</h2>
        </div>
        <span className="count-pill">{total} {total === 1 ? 'rating' : 'ratings'}</span>
      </div>
      <div className="distribution__rows">
        {[5, 4, 3, 2, 1].map((rating, index) => (
          <div className="distribution__row" key={rating}>
            <span className="distribution__label">{rating} <span aria-hidden="true">★</span></span>
            <div
              className="distribution__track"
              role="progressbar"
              aria-label={`${rating} star ratings`}
              aria-valuenow={counts[index]}
              aria-valuemin={0}
              aria-valuemax={max}
            >
              <span style={{ width: `${(counts[index] / max) * 100}%` }} />
            </div>
            <span className="distribution__count">{counts[index]}</span>
          </div>
        ))}
      </div>
    </section>
  );
}

function ReviewCard({ review, onDelete, deleting }) {
  const rating = ratingOf(review);
  return (
    <article className="review">
      <div className="review__avatar" aria-hidden="true">
        {reviewerName(review).slice(0, 1).toUpperCase()}
      </div>
      <div className="review__body">
        <div className="review__topline">
          <div>
            <h3>{reviewerName(review)}</h3>
            <span className="review__date">{formatDate(review.createdAt || review.timestamp || review.updatedAt)}</span>
          </div>
          {rating !== null && <span className="review__rating"><span aria-hidden="true">★</span> {rating}.0</span>}
        </div>
        <p className={reviewText(review) ? '' : 'review__empty'}>
          {reviewText(review) || 'No written comment was provided.'}
        </p>
      </div>
      <button
        className="button button--delete"
        onClick={() => onDelete(review)}
        disabled={deleting}
        aria-label={`Delete review by ${reviewerName(review)}`}
      >
        {deleting ? 'Deleting…' : 'Delete'}
      </button>
    </article>
  );
}

function Dashboard({ user }) {
  const [places, setPlaces] = useState([]);
  const [placesError, setPlacesError] = useState('');
  const [selectedId, setSelectedId] = useState('');
  const [reviews, setReviews] = useState([]);
  const [reviewsError, setReviewsError] = useState('');
  const [page, setPage] = useState(1);
  const [deletingId, setDeletingId] = useState('');
  const [actionMessage, setActionMessage] = useState('');

  useEffect(() => onSnapshot(
    collection(db, 'places'),
    (snapshot) => {
      const next = snapshot.docs.map((item) => ({ id: item.id, ...item.data() }))
        .sort((a, b) => placeName(a).localeCompare(placeName(b)));
      setPlaces(next);
      setPlacesError('');
      setSelectedId((current) => current && next.some((place) => place.id === current)
        ? current
        : (next[0]?.id || ''));
    },
    (error) => setPlacesError(getErrorMessage(error)),
  ), []);

  useEffect(() => {
    setReviews([]);
    setPage(1);
    setReviewsError('');
    if (!selectedId) return undefined;
    return onSnapshot(
      collection(db, 'places', selectedId, 'ratings'),
      (snapshot) => {
        setReviews(snapshot.docs.map((item) => ({ id: item.id, ...item.data() }))
          .sort((a, b) => {
            const date = (value) => value?.toDate ? value.toDate().getTime() : new Date(value || 0).getTime();
            return date(b.createdAt || b.timestamp) - date(a.createdAt || a.timestamp);
          }));
        setReviewsError('');
      },
      (error) => setReviewsError(getErrorMessage(error)),
    );
  }, [selectedId]);

  const selectedPlace = places.find((place) => place.id === selectedId);
  const average = useMemo(() => {
    return selectedPlace ? placeAverage(selectedPlace) : 0;
  }, [selectedPlace]);
  const totalReviews = Number(selectedPlace?.ratingCount) || 0;
  const pageCount = Math.max(1, Math.ceil(reviews.length / PAGE_SIZE));
  const visibleReviews = reviews.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);

  useEffect(() => {
    if (page > pageCount) setPage(pageCount);
  }, [page, pageCount]);

  const deleteReview = async (review) => {
    const rating = ratingOf(review);
    if (!selectedId || rating === null) {
      setActionMessage('This rating has no valid score, so it cannot be safely removed.');
      return;
    }
    if (!window.confirm(`Delete this ${rating}-star review? This action cannot be undone.`)) return;
    setDeletingId(review.id);
    setActionMessage('');
    try {
      const placeRef = doc(db, 'places', selectedId);
      const ratingRef = doc(db, 'places', selectedId, 'ratings', review.id);
      await runTransaction(db, async (transaction) => {
        const [placeSnapshot, ratingSnapshot] = await Promise.all([
          transaction.get(placeRef),
          transaction.get(ratingRef),
        ]);
        if (!placeSnapshot.exists() || !ratingSnapshot.exists()) {
          throw new Error('This review or place no longer exists. Refresh and try again.');
        }
        const place = placeSnapshot.data();
        const count = Math.max(0, Number(place.ratingCount) || 0);
        const sum = Number.isFinite(Number(place.ratingSum))
          ? Number(place.ratingSum)
          : (Number(place.averageRating) || 0) * count;
        const nextCount = Math.max(0, count - 1);
        const nextSum = Math.max(0, sum - rating);
        transaction.delete(ratingRef);
        transaction.update(placeRef, {
          ratingSum: nextSum,
          ratingCount: nextCount,
          averageRating: nextCount ? nextSum / nextCount : 0,
        });
      });
      setActionMessage('Review deleted and place rating totals updated.');
    } catch (error) {
      setActionMessage(getErrorMessage(error));
    } finally {
      setDeletingId('');
    }
  };

  return (
    <div className="app-shell">
      <header className="topbar">
        <Brand compact />
        <div className="topbar__right">
          <span className="admin-pill"><span /> Admin workspace</span>
          <span className="topbar__divider" />
          <div className="account">
            <span className="account__avatar" aria-hidden="true">{(user.email || 'A')[0].toUpperCase()}</span>
            <span className="account__email">{user.email}</span>
          </div>
          <button className="button button--signout" onClick={() => signOut(auth)}>Sign out</button>
        </div>
      </header>

      <main className="dashboard">
        <section className="page-intro">
          <div>
            <span className="eyebrow">PAHARPATH / OVERVIEW</span>
            <h1>Places &amp; reviews</h1>
            <p>Keep an eye on how travelers experience the hills.</p>
          </div>
          <div className="page-intro__date">
            <span className="page-intro__dot" />
            LIVE DATA
          </div>
        </section>

        {placesError && <p className="notice notice--error" role="alert">{placesError}</p>}
        <section className="overview-grid">
          <div className="panel place-picker">
            <label htmlFor="place-select" className="eyebrow">SELECT A PLACE</label>
            <div className="place-picker__select-wrap">
              <select
                id="place-select"
                value={selectedId}
                onChange={(event) => setSelectedId(event.target.value)}
                disabled={!places.length}
              >
                {places.length
                  ? places.map((place) => (
                    <option value={place.id} key={place.id}>
                      {placeName(place)} · {placeAverage(place).toFixed(1)} ★
                    </option>
                  ))
                  : <option value="">No places found</option>}
              </select>
              <span aria-hidden="true">⌄</span>
            </div>
            <p className="place-picker__hint">{places.length} {places.length === 1 ? 'place' : 'places'} in your directory</p>
          </div>

          <div className="panel score-card">
            <div className="score-card__icon" aria-hidden="true">✦</div>
            <div>
              <span className="eyebrow">AVERAGE RATING</span>
              <div className="score-card__score">
                <strong>{average.toFixed(1)}</strong>
                <Stars value={average} />
              </div>
              <span className="score-card__caption">Across {totalReviews} {totalReviews === 1 ? 'review' : 'reviews'}</span>
            </div>
          </div>

          <div className="panel total-card">
            <span className="total-card__icon" aria-hidden="true">✎</span>
            <span className="eyebrow">TOTAL REVIEWS</span>
            <strong>{totalReviews.toLocaleString()}</strong>
            <span className="total-card__caption">For this place</span>
          </div>
        </section>

        <section className="insights-grid">
          <Distribution reviews={reviews} />
          <aside className="tip-card">
            <span className="tip-card__icon" aria-hidden="true">✦</span>
            <span className="eyebrow">COMMUNITY FIRST</span>
            <h2>Every review matters.</h2>
            <p>Thoughtful feedback helps travelers find the places that feel like home.</p>
            <span className="tip-card__decoration" aria-hidden="true">✳</span>
          </aside>
        </section>

        <section className="panel reviews-panel" aria-labelledby="reviews-title">
          <div className="panel__heading reviews-panel__heading">
            <div>
              <span className="eyebrow">THE COMMUNITY SAYS</span>
              <h2 id="reviews-title">Recent reviews <span className="heading-count">{reviews.length}</span></h2>
            </div>
            {reviews.length > 0 && <span className="reviews-panel__range">
              Showing {Math.min((page - 1) * PAGE_SIZE + 1, reviews.length)}–{Math.min(page * PAGE_SIZE, reviews.length)} of {reviews.length}
            </span>}
          </div>
          {actionMessage && <p className={`notice ${actionMessage.includes('deleted') ? 'notice--success' : 'notice--error'}`} role="status">{actionMessage}</p>}
          {reviewsError ? (
            <p className="empty-state" role="alert">{reviewsError}</p>
          ) : !selectedPlace ? (
            <p className="empty-state">Add a place to your Firestore places collection to get started.</p>
          ) : reviews.length === 0 ? (
            <p className="empty-state">No ratings yet for this place.</p>
          ) : (
            <div className="reviews-list">
              {visibleReviews.map((review) => (
                <ReviewCard
                  key={review.id}
                  review={review}
                  onDelete={deleteReview}
                  deleting={deletingId === review.id}
                />
              ))}
            </div>
          )}
          {reviews.length > PAGE_SIZE && (
            <nav className="pagination" aria-label="Review pages">
              <button className="button button--page" onClick={() => setPage((current) => current - 1)} disabled={page === 1}>
                ← <span>Previous</span>
              </button>
              <span>Page <strong>{page}</strong> of {pageCount}</span>
              <button className="button button--page" onClick={() => setPage((current) => current + 1)} disabled={page === pageCount}>
                <span>Next</span> →
              </button>
            </nav>
          )}
        </section>
        <footer className="footer">PAHARPATH <span>·</span> BUILT FOR THE HILLS</footer>
      </main>
    </div>
  );
}

export default function App() {
  const [authStatus, setAuthStatus] = useState('checking');
  const [user, setUser] = useState(null);
  const [loginError, setLoginError] = useState('');
  const [loginBusy, setLoginBusy] = useState(false);
  const [accessDenied, setAccessDenied] = useState(false);

  useEffect(() => {
    if (!isFirebaseConfigured) {
      setAuthStatus('configuration-error');
      return undefined;
    }
    return onAuthStateChanged(auth, async (nextUser) => {
      if (!nextUser) {
        setUser(null);
        setAuthStatus('signed-out');
        return;
      }
      setAuthStatus('checking');
      try {
        const adminSnapshot = await getDoc(doc(db, 'admins', nextUser.uid));
        if (!adminSnapshot.exists()) {
          setUser(null);
          setAccessDenied(true);
          setLoginError('This account is not authorized to access the admin dashboard.');
          await signOut(auth);
          setAuthStatus('signed-out');
          return;
        }
        setAccessDenied(false);
        setLoginError('');
        setUser(nextUser);
        setAuthStatus('authorized');
      } catch (error) {
        setUser(null);
        setLoginError(`Could not verify administrator access: ${getErrorMessage(error)}`);
        setAuthStatus('signed-out');
      }
    });
  }, []);

  const login = async (email, password) => {
    setLoginBusy(true);
    setLoginError('');
    setAccessDenied(false);
    try {
      await signInWithEmailAndPassword(auth, email, password);
    } catch (error) {
      setLoginError(getErrorMessage(error));
    } finally {
      setLoginBusy(false);
    }
  };

  if (authStatus === 'configuration-error') {
    return <main className="config-error">
      <Brand />
      <h1>Firebase configuration needed</h1>
      <p>Add the required <code>VITE_FIREBASE_*</code> values to <code>.env.local</code>, then restart the development server.</p>
    </main>;
  }
  if (authStatus === 'checking') {
    return <main className="loading-screen" aria-live="polite"><Brand /><span className="spinner" /><p>Checking administrator access…</p></main>;
  }
  if (authStatus === 'authorized' && user) return <Dashboard user={user} />;
  return <Login onLogin={login} error={loginError || (accessDenied ? 'This account is not authorized.' : '')} busy={loginBusy} />;
}
