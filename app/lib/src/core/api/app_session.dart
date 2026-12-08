import 'package:lfd_account/lfd_account.dart';

import 'package:archipelago/src/core/api/api_client.dart';

/// The Talivo session on the shared lfd_account code (learnfromdata
/// shared/account/SPEC.md, Session): the JWT and the user on the device, the
/// Firebase exchange, and the account calls every app's API has.
final SessionStore sessionStore = SessionStore(userKey: 'current_user');

final AccountApi accountApi = AccountApi(ApiClient().lfdClient);

/// [AppSession.onExpired] is set by the app shell: sign out, "Session expired".
final AppSession appSession = AppSession(store: sessionStore, api: accountApi);
