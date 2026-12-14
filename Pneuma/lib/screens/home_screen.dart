// Beta navigation always uses a verified Firebase session.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../widgets/screen_actions.dart';

import '../models/app_store.dart';
import '../models/firebase_store.dart';
import '../widgets/notification_dot.dart';
import '../widgets/version_link.dart';
import 'home_page.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/pneuma_icons.dart';
import 'post_screens.dart';
import 'circles_screens.dart';
import 'account_screens.dart';
import 'feed_screen.dart';
import 'account_deletion_screen.dart';

enum _AppPage {
  circles('Circles', PneumaIcons.circles),
  create('Create', PneumaIcons.create),
  home('Home', PneumaIcons.home),
  feed('Feed', PneumaIcons.feed),
  account('Account', PneumaIcons.account);

  const _AppPage(this.label, this.icon);
  final String label;
  final IconData icon;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.user,
    required this.themeMode,
    required this.onThemeChanged,
    required this.onSignOut,
    this.store,
  });
  final AppStore? store;
  final User user;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;
  final Future<void> Function() onSignOut;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final AppStore _store = widget.store ?? FirebaseStore(user: widget.user);
  String? _lastError;
  @override
  void initState() {
    super.initState();
    _store.addListener(_reportError);
    _store.addListener(_syncTheme);
    _store.addListener(_openFeedTag);
    _syncTheme();
  }

  bool _themeSyncQueued = false;
  bool _feedNavigationQueued = false;
  void _openFeedTag() {
    if (_store.feedTagRequest == null || _feedNavigationQueued) return;
    _feedNavigationQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _feedNavigationQueued = false;
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      _navigate(_AppPage.feed);
    });
  }

  void _syncTheme() {
    if (_store.darkMode == null || _themeSyncQueued) return;
    final mode = _store.darkMode! ? ThemeMode.dark : ThemeMode.light;
    if (mode == widget.themeMode) return;
    _themeSyncQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _themeSyncQueued = false;
      if (mounted && _store.darkMode != null) {
        final latest = _store.darkMode! ? ThemeMode.dark : ThemeMode.light;
        if (latest != widget.themeMode) widget.onThemeChanged(latest);
      }
    });
  }

  // The shared messenger also shows failures while a detail page is open.
  void _reportError() {
    if (_store.error == null) {
      _lastError = null;
      return;
    }
    if (!mounted || _lastError == _store.error) return;
    _lastError = _store.error;
    final message = _lastError!;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    });
  }

  final _scaffold = GlobalKey<ScaffoldState>();
  _AppPage _page = _AppPage.home;
  bool _signingOut = false;
  @override
  void dispose() {
    _store.removeListener(_reportError);
    _store.removeListener(_syncTheme);
    _store.removeListener(_openFeedTag);
    _store.dispose();
    super.dispose();
  }

  // Close the account menu before changing the destination.
  void _navigate(_AppPage page) {
    _scaffold.currentState?.closeDrawer();
    setState(() => _page = page);
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    try {
      await widget.onSignOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to log out. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  Widget _menu() => SafeArea(
    child: Column(
      children: [
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('PNEUMA · BETA'),
        ),
        ListTile(
          leading: ProfileAvatar(person: _store.profile),
          title: Text(_store.profile.name),
          subtitle: const Text('Account and settings'),
          onTap: () => _navigate(_AppPage.account),
        ),
        const Spacer(),
        TextButton.icon(
          onPressed: _signingOut ? null : _signOut,
          icon: const Icon(Icons.logout),
          label: const Text('Log out'),
        ),
        const VersionLink(),
        const SizedBox(height: 16),
      ],
    ),
  );

  Widget _navigationIcon(_AppPage page) {
    final mention =
        page == _AppPage.circles &&
        _store.circles.any(
          (circle) => _store.homeActivity.circleMentionUnread(_store, circle),
        );
    final unread = switch (page) {
      _AppPage.home =>
        _store.homeActivity.inbox(_store, forBadge: true).isNotEmpty,
      _AppPage.circles => _store.circles.any(
        (circle) => _store.homeActivity.circleUnread(_store, circle),
      ),
      _AppPage.account => _store.homeActivity.requestsUnread(_store),
      _ => false,
    };
    return SizedBox(
      width: 36,
      height: 36,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            page.icon,
            size: 28,
            color: Theme.of(context).colorScheme.primary,
          ),
          if (unread || mention)
            Positioned(
              right: 0,
              top: 0,
              child: NotificationDot(visible: true, mention: mention),
            ),
        ],
      ),
    );
  }

  Widget _bottomBar() {
    final width = MediaQuery.sizeOf(context).width;
    final horizontalPadding = width < 360 ? 8.0 : 16.0;
    final scaledLabel = MediaQuery.textScalerOf(context).scale(11);
    final barHeight = scaledLabel + 54 > 70 ? scaledLabel + 54 : 70.0;
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          8,
          horizontalPadding,
          12,
        ),
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(
                  color: theme.colorScheme.primary,
                  width: 3,
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(19),
                child: NavigationBarTheme(
                  data: NavigationBarThemeData(
                    labelTextStyle: WidgetStateProperty.resolveWith(
                      (states) => theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        fontWeight: states.contains(WidgetState.selected)
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: states.contains(WidgetState.selected)
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  child: NavigationBar(
                    height: barHeight,
                    backgroundColor: theme.colorScheme.surface,
                    selectedIndex: _page.index,
                    labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                    onDestinationSelected: (index) =>
                        _navigate(_AppPage.values[index]),
                    destinations: [
                      for (final page in _AppPage.values)
                        NavigationDestination(
                          key: ValueKey('nav-${page.name}'),
                          icon: _navigationIcon(page),
                          label: page.label,
                          tooltip: page.label,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _home() => HomePage(
    store: _store,
    onCreate: (kind) async {
      final saved = await pushScreen<bool>(
        context,
        (_) => CreatePostScreen(store: _store, kind: kind),
      );
      if (saved == true && mounted) _navigate(_AppPage.home);
    },
    onExploreFeed: () => _navigate(_AppPage.feed),
  );

  Widget _content() => switch (_page) {
    _AppPage.home => _home(),
    _AppPage.circles => CirclesPage(store: _store),
    _AppPage.feed => FeedPage(store: _store),
    _AppPage.create => CreatePage(
      store: _store,
      onCreated: () => _navigate(_AppPage.home),
    ),
    _AppPage.account => AccountPage(
      store: _store,
      themeMode: widget.themeMode,
      onThemeChanged: widget.onThemeChanged,
    ),
  };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _store,
    builder: (context, _) {
      if (_store.deletionPending || _store.deletingAccount) {
        return Scaffold(
          appBar: AppBar(title: const Text('Account deletion')),
          body: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              AccountDeletionPanel(store: _store),
              const SizedBox(height: 20),
              TextButton(
                onPressed: _store.deletingAccount || _signingOut
                    ? null
                    : _signOut,
                child: const Text('Log out'),
              ),
            ],
          ),
        );
      }
      if (!_store.loading && !_store.safety.ready) {
        return Scaffold(
          appBar: AppBar(title: const Text('Community safety')),
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_store.safety.error ?? 'Checking community safety…'),
                TextButton(onPressed: _signOut, child: const Text('Log out')),
              ],
            ),
          ),
        );
      }
      final wide = MediaQuery.sizeOf(context).width >= 900;
      return Scaffold(
        key: _scaffold,
        drawer: Drawer(child: _menu()),
        appBar: AppBar(
          title: _page == _AppPage.home ? null : Text(_page.label),
          centerTitle: true,
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  'assets/branding/ruach-v094.png',
                  width: 36,
                  height: 36,
                  semanticLabel: 'Pneuma — Ruach',
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: _bottomBar(),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              if (_store.error != null || _store.loading || _store.saving)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  child: Text(
                    _store.error ?? (_store.loading ? 'Loading…' : 'Saving…'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              Expanded(
                child: _store.loading
                    ? const Center(child: CircularProgressIndicator())
                    : _page == _AppPage.feed
                    ? _content()
                    : _page == _AppPage.home
                    ? Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 850),
                          child: SizedBox(
                            width: double.infinity,
                            child: _content(),
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        padding: EdgeInsets.all(wide ? 32 : 16),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 850),
                            child: SizedBox(
                              width: double.infinity,
                              child: _content(),
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
