import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/prefs/user_prefs_provider.dart';

final activeBookIdProvider = NotifierProvider<ActiveBookController, String?>(
  ActiveBookController.new,
);

class ActiveBookController extends Notifier<String?> {
  @override
  String? build() => ref.watch(prefsRepositoryProvider).loadActiveBookId();

  Future<void> select(String bookId) async {
    if (state == bookId) return;
    await ref.read(prefsRepositoryProvider).saveActiveBookId(bookId);
    state = bookId;
  }
}
