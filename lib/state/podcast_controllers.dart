import 'package:flowingpod/core/models/netease_radio.dart';
import 'package:flowingpod/state/netease_auth_controller.dart';
import 'package:flowingpod/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final djCategoriesProvider = FutureProvider<List<NeteaseRadioCategory>>(
  (ref) => ref.watch(neteaseRepositoryProvider).fetchDjCategories(),
);

final recommendedRadiosProvider = FutureProvider<List<NeteaseRadio>>(
  (ref) => ref.watch(neteaseRepositoryProvider).fetchRecommendedRadios(),
);

final djHotRadiosProvider = FutureProvider<List<NeteaseRadio>>(
  (ref) => ref.watch(neteaseRepositoryProvider).fetchHotRadios(),
);

final djCategoryRadiosProvider =
    FutureProvider.family<List<NeteaseRadio>, int>(
      (ref, categoryId) => ref
          .watch(neteaseRepositoryProvider)
          .fetchCategoryHotRadios(categoryId: categoryId),
    );

final radioDetailProvider = FutureProvider.family<NeteaseRadio, int>(
  (ref, radioId) =>
      ref.watch(neteaseRepositoryProvider).fetchRadioDetail(radioId),
);

final radioProgramsProvider =
    FutureProvider.family<List<NeteaseDjProgram>, int>(
      (ref, radioId) => ref
          .watch(neteaseRepositoryProvider)
          .fetchRadioPrograms(radioId: radioId),
    );

final subscribedRadiosProvider = FutureProvider<List<NeteaseRadio>>((ref) {
  final loggedIn = ref.watch(
    neteaseAuthProvider.select((state) => state.isLoggedIn),
  );
  if (!loggedIn) return Future.value(const <NeteaseRadio>[]);
  return ref.watch(neteaseRepositoryProvider).fetchSubscribedRadios();
});
