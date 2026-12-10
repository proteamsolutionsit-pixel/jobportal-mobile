/// Who is signed in, and everything that changes that.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../data/models/models.dart';

/// The session, as the shell needs to see it.
sealed class AuthState {
  const AuthState();
}

/// Before the cold-start `/api/auth/me` has answered. The splash holds here.
class AuthUnknown extends AuthState {
  const AuthUnknown();
}

class SignedOut extends AuthState {
  const SignedOut({this.notice});

  /// Why the session ended, when the sign-in screen has something to say about
  /// it — today only [notASeekerMessage]. Null for an ordinary sign-out.
  final String? notice;
}

/// What a recruiter, admin or agency account is told when it signs in here.
///
/// One sentence and where to go instead. The account is real and the password
/// was right; it is simply the wrong app, and saying "invalid credentials"
/// would send them hunting for a password problem they do not have.
const notASeekerMessage =
    'This app is for job seekers. Recruiters and employers can sign in at '
    'jobsflood.com.';

/// Thrown by every sign-in path when the account is not a seeker's, AFTER the
/// server session has been ended. An [ApiException] so every screen that
/// already shows `e.message` for a refused sign-in shows this one too.
class NotASeekerException extends ApiException {
  const NotASeekerException()
      : super(kind: ApiErrorKind.forbidden, message: notASeekerMessage);
}

class SignedIn extends AuthState {
  const SignedIn(this.user);
  final UserOut user;

  /// **Enforced in the auth dependency, not by this redirect.** A client that
  /// ignored it would still be refused server-side; honouring it is the right
  /// UX, not the control.
  bool get mustSetPassword => user.mustSetPassword;
}

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    // A 401 anywhere in the app drops the session here too, so no screen is
    // left rendering a signed-in shell over a dead cookie.
    ref.listen(sessionExpiredProvider, (previous, next) {
      if (previous != null && next > previous) state = const SignedOut();
    });
    return const AuthUnknown();
  }

  /// Cold start. Cheap when there is no cookie at all; a round trip otherwise.
  ///
  /// **A stored cookie is not proof of a valid session** — the token can be
  /// expired, or its `tv` claim can no longer match `users.token_version` after
  /// a "sign out everywhere". Only the server can answer that, and it answers
  /// with a 401.
  Future<void> restore() async {
    final api = ref.read(apiClientProvider);
    if (!await api.hasStoredSession()) {
      state = const SignedOut();
      return;
    }
    try {
      await _accept(await ref.read(authRepositoryProvider).me());
    } on ApiException catch (e) {
      // Including the 401, which the client has already used to clear the jar.
      // A rejected non-seeker has already been given its notice by _accept.
      if (e is! NotASeekerException) state = const SignedOut();
    }
  }

  Future<UserOut> login({required String email, required String password}) async {
    final user = await ref.read(authRepositoryProvider).login(
          email: email,
          password: password,
        );
    return _accept(user);
  }

  /// Sign in with Google.
  ///
  /// Two steps, and the split matters: the SDK produces a token, and the SERVER
  /// decides whether it means anything. Nothing here inspects the token or
  /// trusts a single claim in it.
  Future<UserOut> loginWithGoogle(String idToken) async {
    final user =
        await ref.read(authRepositoryProvider).loginWithGoogle(idToken);
    return _accept(user, google: true);
  }

  Future<UserOut> verifyLoginCode({
    required String email,
    required String code,
  }) async {
    final user = await ref.read(authRepositoryProvider).verifyLoginCode(
          email: email,
          code: code,
        );
    return _accept(user);
  }

  Future<UserOut> register({
    required String fullName,
    required String email,
    required String password,
    String? passwordConfirm,
    String? phone,
    bool? isFresher,
    int? experienceYears,
    int? experienceMonths,
    required bool acceptTerms,
    bool marketingOptIn = false,
  }) async {
    final user = await ref.read(authRepositoryProvider).register(
          fullName: fullName,
          email: email,
          password: password,
          passwordConfirm: passwordConfirm,
          phone: phone,
          isFresher: isFresher,
          experienceYears: experienceYears,
          experienceMonths: experienceMonths,
          acceptTerms: acceptTerms,
          marketingOptIn: marketingOptIn,
        );
    return _accept(user);
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    state = const SignedOut();
  }

  /// Bumps `users.token_version`, killing every token already issued on every
  /// device. There is no session table; this is the revocation mechanism.
  Future<void> logoutEverywhere() async {
    await ref.read(authRepositoryProvider).logoutEverywhere();
    state = const SignedOut();
  }

  /// Drop the session locally without calling the server.
  ///
  /// For the one case where the server has already ended it: deleting the
  /// account. Calling `/api/auth/logout` afterwards would be a request from an
  /// account that no longer exists.
  void markSignedOut() => state = const SignedOut();

  /// After a password change or an email verification, so the shell picks up
  /// `must_set_password` clearing and the verified badge.
  Future<void> refresh() async {
    try {
      await _accept(await ref.read(authRepositoryProvider).me());
    } on ApiException catch (e) {
      if (e is! NotASeekerException) state = const SignedOut();
    }
  }

  /// The ONE gate every session passes through: password, Google, emailed
  /// code, registration, cold-start restore and refresh.
  ///
  /// This app is the job seeker's. A recruiter, admin, agency or resume
  /// uploader signing in here would land on seeker screens whose every call
  /// answers 403 — so the session is ended **on the server** (not just
  /// forgotten locally: a token left alive is a live token) and the sign-in
  /// screen says where they should go instead.
  ///
  /// Not a security control — the server refuses every seeker route to every
  /// other role regardless. It is the difference between a clear sentence and
  /// a broken app.
  Future<UserOut> _accept(UserOut user, {bool google = false}) async {
    if (user.isSeeker) {
      state = SignedIn(user);
      return user;
    }
    try {
      await ref.read(authRepositoryProvider).logout();
    } catch (_) {
      // The repository clears the jar whatever the server said; a failed
      // network call must not leave this person signed in to the wrong app.
    }
    if (google) {
      // So the next tap offers the account picker instead of silently reusing
      // the same recruiter account.
      try {
        await ref.read(googleSignInServiceProvider).signOut();
      } catch (_) {}
    }
    state = const SignedOut(notice: notASeekerMessage);
    throw const NotASeekerException();
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

/// The signed-in user, or null. For screens that only need the identity.
final currentUserProvider = Provider<UserOut?>((ref) {
  final state = ref.watch(authControllerProvider);
  return state is SignedIn ? state.user : null;
});
