import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:share_plus/share_plus.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../data/app_state.dart';
import '../data/backend.dart';
import '../data/models.dart';
import '../data/round_score.dart';
import '../music/session_playback.dart';
import '../music/audio_log.dart';
import '../widgets/profile.dart';
import '../widgets/game_stage.dart';
import '../widgets/challenge_result.dart';
import '../widgets/action_card.dart';
import '../widgets/theme.dart';
import '../widgets/motion.dart';
import '../widgets/list_wait.dart';
import 'catalog.dart';
import 'leaderboard.dart';

class GameScreen extends StatefulWidget {
  final AppState state;
  final GameSnapshot initial;
  const GameScreen({super.key, required this.state, required this.initial});
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  late GameSnapshot game = widget.initial;
  late final playback = SessionPlayback(
    firstIndex: game.index,
    clipSeconds: game.clipSeconds,
    gameId: game.id,
    legacyStart: game.code != null && !game.sharedClips,
    shareStart: game.sharedClips
        ? (index, start) => widget.state.backend.shareClipStart(
            game.id,
            index,
            start,
            url: game.audio[index],
          )
        : null,
  );
  bool get snippet => game.mode == GameMode.snippet;
  final cuePlayer = AudioPlayer(
    handleInterruptions: false,
    handleAudioSessionActivation: false,
  );
  String get bestKey => snippet
      ? 'best_${game.rulesKey}:${game.entry.key}'
      : 'best_v${game.classicVersion}:${game.entry.key}';
  Future<Leaderboard> loadBoard() => widget.state.backend.board(
    'all',
    game.rankingScope!,
    classicVersion: game.classicVersion,
    limit: 3,
  );
  bool preparing = false, sessionReady = false, loadedSent = false;
  int preparedCount = 0;
  AnswerTap? pending;
  RoundScore? roundScore;
  bool retrySubmission = false;
  double lastScore = 0;
  int previousTotalElapsed = 0, lastStreak = 0;

  final Map<int, RoundMemory> memories = {};
  Future<Leaderboard>? resultBoard;
  late final Future<String?>? resultPortrait = game.entry.kind == 'artist'
      ? widget.state.backend.artistPortrait(game.entry)
      : null;
  late final previousBest =
      (widget.state.prefs.get(bestKey) as num?)?.toDouble() ?? 0.0;
  WebSocketChannel? channel;
  StreamSubscription<dynamic>? subscription;
  Timer? ticker, startTimer;
  final playClock = ValueNotifier<int>(0);
  int preparedIndex = -1, scheduledIndex = -1, ticks = 0;
  bool audioReady = false;
  bool connecting = false,
      busy = false,
      polling = false,
      online = false,
      recorded = false,
      background = false,
      leaving = false;
  String? error;
  String? audioError;
  String? preparationError;
  final shareKey = GlobalKey();
  late final uid = widget.state.backend.uid;
  int get total => game.audio.length;
  Player get me => game.players.firstWhere((p) => p.uid == uid);
  int get now => widget.state.backend.now;
  @override
  void initState() {
    super.initState();
    widget.state.setActiveGame(game.id);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      apply(game);
      connect();
    });
    ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted) return;
      playClock.value = now;
      ticks++;
      // WebSocket carries changes; HTTP is also a recovery snapshot after disconnect.
      if (ticks % 30 == 0 && !polling && !leaving) {
        if (!background &&
            !preparing &&
            (preparationError != null || audioError != null)) {
          retryAudio();
        }
        if (!background && channel == null) unawaited(connect());
        if (retrySubmission && pending != null && !me.answered) {
          unawaited(submit(pending!));
        } else {
          unawaited(refresh());
        }
      }
      if (!snippet && game.phase == 'playing' && now >= game.deadline) {
        unawaited(playback.pause());
        if (!me.answered && pending == null && roundScore == null) {
          setState(() => present(RoundScore.timeout(me.score ?? lastScore)));
        }
      }
    });
  }

  Future<void> connect() async {
    if (connecting || channel != null) return;
    connecting = true;
    try {
      final socket = await widget.state.backend.live(game.id);
      if (!mounted) {
        socket.sink.close();
        return;
      }
      channel = socket;
      subscription = socket.stream.listen(
        (data) {
          if (mounted) {
            online = true;
            apply(GameSnapshot.fromJson(jsonDecode(data as String) as Json));
          }
        },
        onError: (_) {
          if (mounted) setState(() => online = false);
        },
        onDone: () {
          channel = null;
          if (mounted) setState(() => online = false);
        },
      );
    } catch (_) {
      if (mounted) setState(() => online = false);
    } finally {
      connecting = false;
    }
  }

  Future<bool> refresh() async {
    polling = true;
    try {
      final next = await widget.state.backend.game(game.id);
      if (mounted) apply(next);
      return true;
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
      return false;
    } finally {
      polling = false;
    }
  }

  Future<void> playCue(String name, int round) async {
    try {
      await cuePlayer.setAsset('assets/sounds/$name.wav');
      if (mounted &&
          !background &&
          !leaving &&
          game.index == round &&
          roundScore != null) {
        await cuePlayer.play();
      }
    } catch (e, stack) {
      audioLog(
        'failed',
        stage: 'answer_cue',
        gameId: game.id,
        index: round,
        error: e,
        stack: stack,
      );
    }
  }

  void apply(GameSnapshot next) {
    if (!mounted || leaving || next.serverNow < game.serverNow) return;
    if ((next.audioRevision ?? 0) < (game.audioRevision ?? 0)) return;
    if ((next.index < game.index && next.phase != 'finished') ||
        (next.index == game.index &&
            game.phase == 'reveal' &&
            next.phase == 'playing')) {
      return;
    }
    final previousPhase = game.phase;
    if (next.phase == 'loading' && game.phase != 'loading') loadedSent = false;
    var changed = game.audio.length;
    if (next.audioRevision != game.audioRevision) {
      changed = 0;
      while (changed < next.audio.length &&
          changed < game.audio.length &&
          next.audio[changed] == game.audio[changed]) {
        changed++;
      }
      playback.invalidateFrom(changed);
      preparedCount = playback.bufferedUntil;
      loadedSent = false;
      preparationError = null;
      if (changed <= next.index) {
        startTimer?.cancel();
        unawaited(playback.pause());
        sessionReady = false;
        audioReady = false;
        scheduledIndex = preparedIndex = -1;
      }
    }
    if (next.index != game.index || changed == next.index) {
      pending = null;
      retrySubmission = false;
      roundScore = null;
      audioError = null;
    }
    setState(() {
      game = next;
      error = null;
    });
    if ((!sessionReady || playback.bufferedUntil < total) &&
        !preparing &&
        preparationError == null &&
        audioError == null &&
        !['finished', 'aborted'].contains(game.phase)) {
      unawaited(prepareSession());
    }
    if (sessionReady &&
        !background &&
        game.phase == 'loading' &&
        !loadedSent &&
        preparedCount > game.index) {
      loadedSent = true;
      unawaited(reportLoaded());
    }
    if (sessionReady &&
        (game.phase == 'loading' || game.phase == 'playing') &&
        preparedCount > game.index &&
        preparedIndex != game.index &&
        !background) {
      preparedIndex = game.index;
      unawaited(prepare(game.index));
    }
    if (game.phase == 'playing' &&
        audioReady &&
        preparedIndex == game.index &&
        pending == null &&
        roundScore == null &&
        !me.answered &&
        scheduledIndex != game.index &&
        !background) {
      scheduledIndex = game.index;
      final delay = (game.startsAt - now).clamp(0, 10000);
      startTimer?.cancel();
      final round = game.index;
      startTimer = Timer(Duration(milliseconds: delay), () async {
        if (!mounted ||
            game.index != round ||
            game.phase != 'playing' ||
            background) {
          return;
        }
        try {
          if (snippet) {
            if (!me.answered && pending == null) await playback.replay();
          } else {
            await playback.play(
              Duration(milliseconds: (now - game.startsAt).clamp(0, 9999)),
            );
          }
        } catch (e, stack) {
          audioLog(
            'failed',
            stage: 'play',
            gameId: game.id,
            index: round,
            error: e,
            stack: stack,
          );
          if (mounted &&
              game.index == round &&
              game.phase == 'playing' &&
              !leaving) {
            setState(() => audioError = '播放中断，正在自动重试…');
          }
        }
      });
    }
    if (previousPhase != game.phase &&
        ['reveal', 'finished', 'aborted'].contains(game.phase)) {
      startTimer?.cancel();
      unawaited(playback.pause());
    }
    if (game.phase == 'finished' || game.phase == 'aborted') {
      audioError = null;
      preparationError = null;
      widget.state.setActiveGame(null);
    }
    final revealed = game.phase == 'reveal';
    final key = game.question?.correct ?? game.question?.answerKey;
    if (me.answered &&
        key != null &&
        (revealed || (game.phase == 'playing' && me.award != null))) {
      final correct = me.choice == key;
      final award =
          me.award ??
          (
            elapsed: me.elapsed - previousTotalElapsed,
            base: (me.score ?? 0) - lastScore,
            combo: 0,
            perfect: 0,
          );
      if (revealed && pending != null && me.choice == null) {
        showError(context, '本题提交未及时送达，成绩已同步');
      }
      if (!revealed || !memories.containsKey(game.index)) {
        present(
          RoundScore(
            me.choice,
            correct,
            me.streak ?? (correct ? lastStreak + 1 : 0),
            award,
            me.score!,
          ),
        );
      }
      pending = null;
      retrySubmission = false;
      if (revealed && !memories.containsKey(game.index)) {
        memories[game.index] = RoundMemory(
          game.question!.track!,
          switch (me.choice) {
            null => RoundOutcome.timeout,
            -1 => RoundOutcome.skip,
            _ => correct ? RoundOutcome.hit : RoundOutcome.miss,
          },
          award.elapsed,
        );
        previousTotalElapsed = me.elapsed;
        lastScore = me.score!;
        lastStreak = roundScore!.streak;
      }
    }
    if (revealed) {
      if (sessionReady &&
          game.index < total - 1 &&
          preparedCount > game.index + 1) {
        unawaited(primeNext(game.index + 1));
      }
    }
    if (game.phase == 'finished' && game.persisted) {
      ticker?.cancel();
    }
    if (game.phase == 'finished' && !recorded) {
      recorded = true;
      if (!snippet && game.classicVersion == 3 && total == 10) {
        unawaited(widget.state.saveBest(me.score ?? 0));
      }
      if ((me.score ?? 0) > previousBest) {
        unawaited(
          !snippet && game.classicVersion == 3
              ? widget.state.prefs.setDouble(bestKey, me.score!)
              : widget.state.prefs.setInt(bestKey, me.score!.toInt()),
        );
      }
    }
  }

  Future<void> primeNext(int index) async {
    try {
      await playback.select(index);
    } catch (e, stack) {
      audioLog(
        'failed',
        stage: 'prime',
        gameId: game.id,
        index: index,
        error: e,
        stack: stack,
      );
      // Prefetch failure is retried by prepare() when this round actually starts.
      // It must never leave a fatal message on the current round or result page.
    }
  }

  Future<void> reportLoaded() async {
    try {
      final next = await widget.state.backend.action(game.id, 'loaded', {
        'index': game.index,
        'buffered': preparedCount,
        'audioRevision': ?game.audioRevision,
      });
      if (mounted) apply(next);
    } catch (e) {
      loadedSent = false;
      audioLog(
        'failed',
        stage: 'report_loaded',
        gameId: game.id,
        index: game.index,
        buffered: preparedCount,
        error: e,
      );
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> prepareSession() async {
    if (preparing || leaving || ['finished', 'aborted'].contains(game.phase)) {
      return;
    }
    setState(() {
      preparing = true;
      preparationError = null;
    });
    audioLog(
      'start',
      stage: 'preparation',
      gameId: game.id,
      buffered: playback.bufferedUntil,
    );
    final source = game;
    playback.resumeAt(game.index);
    var stage = 'preparation';
    try {
      Future<void> progress(int count) async {
        if (!mounted || leaving || game.audioRevision != source.audioRevision) {
          return;
        }
        setState(() {
          preparedCount = count;
        });
        final index = game.index;
        if (!sessionReady &&
            count > index &&
            (index > 0 ||
                count >= total.clamp(1, 3) ||
                game.phase == 'playing')) {
          stage = 'select';
          await playback.select(index);
          stage = 'preparation';
          if (!mounted || leaving) return;
          if (source.audio[index] != game.audio.elementAtOrNull(index)) return;
          sessionReady = true;
          audioReady = true;
          audioError = null;
          preparedIndex = index;
          if (game.phase == 'playing') apply(game);
        }
        if (sessionReady && !background) {
          // Acknowledge every new buffered clip, including during play.
          loadedSent = true;
          await reportLoaded();
        }
      }

      // Retry also acknowledges existing clips if the opening player failed.
      if (playback.clips.isNotEmpty) await progress(playback.bufferedUntil);
      if (game.audioRevision == source.audioRevision) {
        await playback.prepareAll(source.audio, progress);
      }
      if (playback.bufferedUntil == total) {
        audioLog(
          'complete',
          stage: 'preparation',
          gameId: game.id,
          buffered: playback.bufferedUntil,
        );
      }
    } catch (e, stack) {
      audioLog(
        'failed',
        stage: stage,
        gameId: game.id,
        index: stage == 'select' ? game.index : playback.bufferedUntil,
        buffered: playback.bufferedUntil,
        error: e,
        stack: stack,
      );
      if (mounted &&
          !leaving &&
          !['finished', 'aborted'].contains(game.phase)) {
        if (source.audioRevision != game.audioRevision) return;
        if (e is AudioPreparationFailure &&
            ['download', 'decode', 'waveform', 'analysis'].contains(e.stage) &&
            game.audioRevision != null &&
            !background) {
          setState(() => preparationError = '试听暂不可用，正在自动换歌…');
          try {
            final next = await widget.state.backend.action(
              game.id,
              'replace-audio',
              {'index': e.index, 'url': source.audio[e.index]},
            );
            if (mounted) apply(next);
          } catch (error) {
            audioLog(
              'failed',
              stage: 'replace_audio',
              gameId: game.id,
              index: e.index,
              error: error,
            );
            if (mounted) setState(() => preparationError = '等待网络恢复，正在自动重试…');
          }
        } else {
          setState(
            () => preparationError = e is AudioPreparationFailure
                ? e.toString().replaceAll('请重试', '正在自动重试…')
                : '音乐准备中断，正在自动重试…',
          );
        }
      }
    } finally {
      preparing = false;
      if (mounted &&
          !background &&
          !leaving &&
          game.audioRevision != source.audioRevision &&
          playback.bufferedUntil < total) {
        unawaited(prepareSession());
      }
    }
  }

  void retryAudio() {
    if (leaving || ['finished', 'aborted'].contains(game.phase)) return;
    audioLog(
      'retry',
      stage: 'automatic',
      gameId: game.id,
      index: game.index,
      buffered: preparedCount,
    );
    if (preparationError != null ||
        !sessionReady ||
        preparedCount <= game.index) {
      unawaited(prepareSession());
    }
    if (audioError != null) {
      audioError = null;
      audioReady = false;
      playback.selected = -1;
      preparedIndex = -1;
      scheduledIndex = -1;
    }
    loadedSent = false;
    apply(game);
    unawaited(refresh());
  }

  void present(RoundScore result) {
    final firstFeedback = roundScore == null;
    roundScore = result;
    if (!firstFeedback || background) return;
    final perfect = result.award.perfect > 0;
    if (perfect) {
      HapticFeedback.heavyImpact();
    } else if (result.correct) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.mediumImpact();
    }
    unawaited(
      playCue(
        perfect
            ? 'perfect'
            : !result.correct
            ? 'miss'
            : result.streak >= 2
            ? 'combo'
            : 'hit',
        game.index,
      ),
    );
  }

  void answer(int choice) {
    final elapsed = now - game.startsAt;
    if (pending != null ||
        roundScore != null ||
        me.answered ||
        game.phase != 'playing' ||
        elapsed < 0 ||
        (!snippet && elapsed >= 10000)) {
      return;
    }
    final tap = (
      url: game.audio[game.index],
      index: game.index,
      choice: choice,
      elapsedMs: elapsed,
    );
    setState(() => pending = tap);
    HapticFeedback.selectionClick();
    startTimer?.cancel();
    unawaited(playback.pause());
    unawaited(submit(tap, retryImmediately: true));
  }

  Future<void> submit(AnswerTap tap, {bool retryImmediately = false}) async {
    retrySubmission = false;
    try {
      final next = await widget.state.backend.action(game.id, 'answer', {
        'index': tap.index,
        'choice': tap.choice,
        'elapsedMs': tap.elapsedMs,
        if (game.audioRevision != null) 'url': tap.url,
      });
      if (mounted) apply(next);
    } catch (_) {
      if (!mounted || leaving || pending != tap) return;
      final synced = await refresh();
      if (!mounted ||
          leaving ||
          pending != tap ||
          me.answered ||
          game.phase != 'playing') {
        return;
      }
      if (retryImmediately && synced) {
        await submit(tap);
        return;
      }
      setState(() => retrySubmission = true);
    }
  }

  Future<void> prepare(int index) async {
    startTimer?.cancel();
    audioReady = false;
    try {
      await playback.select(index);
      if (!mounted ||
          background ||
          game.index != index ||
          playback.selected != index) {
        return;
      }
      audioReady = true;
      audioError = null;
      apply(game);
    } catch (e, stack) {
      audioLog(
        'failed',
        stage: 'select',
        gameId: game.id,
        index: index,
        error: e,
        stack: stack,
      );
      if (mounted &&
          game.index == index &&
          ['playing', 'loading'].contains(game.phase) &&
          !leaving) {
        setState(() => audioError = '播放中断，正在自动重试…');
      }
    }
  }

  Future<void> command(String action, [Json body = const {}]) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final next = await widget.state.backend.action(game.id, action, body);
      if (mounted) apply(next);
    } catch (e) {
      if (mounted) {
        showError(context, e);
        await refresh();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> leave() async {
    if (leaving) return;
    final finished = ['finished', 'aborted'].contains(game.phase);
    if (!finished) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('离开这局？'),
          content: Text(game.code == null ? '本局进度将结束。' : '游戏开始后离开，会结束这个房间的对局。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('继续猜'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('离开'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    leaving = true;
    await playback.pause();
    try {
      if (!finished) await widget.state.backend.action(game.id, 'leave');
      await widget.state.setActiveGame(null);
    } catch (e) {
      if (e is ApiException && (e.status == 403 || e.status == 404)) {
        await widget.state.setActiveGame(null);
      } else if (mounted) {
        showError(context, '离开请求未确认，可从首页「继续上一局」返回');
      }
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    background = state != AppLifecycleState.resumed;
    if (background) {
      startTimer?.cancel();
      unawaited(cuePlayer.pause());
      unawaited(playback.pause());
    } else {
      if (game.phase == 'loading' || game.phase == 'playing') {
        preparedIndex = -1;
      }
      scheduledIndex = -1;
      loadedSent = false;
      if (preparationError != null) unawaited(prepareSession());
      if (sessionReady) unawaited(reportLoaded());
      refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    playClock.dispose();
    startTimer?.cancel();
    subscription?.cancel();
    channel?.sink.close();
    unawaited(cuePlayer.dispose());
    unawaited(playback.dispose());
    super.dispose();
  }

  Future<void> share() async {
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final boundary =
          shareKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox;
      await SharePlus.instance.share(
        ShareParams(
          text:
              '我在 RiffRush 的${game.entry.title}专场拿到了 ${(me.score ?? 0).toStringAsFixed(1)} 分，你能猜出几首？',
          files: [
            XFile.fromData(
              bytes!.buffer.asUint8List(),
              mimeType: 'image/png',
              name: 'RiffRush.png',
            ),
          ],
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (mounted) showError(context, '暂时无法分享，请稍后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayed = game;
    final inQuestion =
        sessionReady &&
        ['playing', 'reveal'].contains(game.phase) &&
        preparedCount > game.index;
    final stageAccent = game.phase == 'finished'
        ? gold
        : game.phase == 'reveal'
        ? (roundScore?.correct == true ? mint : pink)
        : pink;
    return PopScope(
      canPop: leaving || ['finished', 'aborted'].contains(game.phase),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) leave();
      },
      child: Scaffold(
        appBar: inQuestion
            ? null
            : AppBar(
                leading: IconButton(
                  tooltip: '离开',
                  onPressed: leave,
                  icon: const StudioIcon(StudioMark.close, size: 21),
                ),
                title: Text(
                  game.phase == 'finished'
                      ? '挑战结算'
                      : game.code == null
                      ? (snippet ? '片段猜歌 · ${game.clipSeconds} 秒' : '经典挑战')
                      : '朋友对战',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                actions: [
                  if (!online)
                    const Padding(
                      padding: EdgeInsets.only(right: 20),
                      child: StudioIcon(StudioMark.wait, size: 20, color: gold),
                    ),
                ],
              ),
        body: StageBackdrop(
          accent: stageAccent,
          child: SafeArea(
            child: MotionSwap.game(
              child: inQuestion
                  ? Center(
                      key: const ValueKey('gameplay'),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: ValueListenableBuilder<int>(
                          valueListenable: playClock,
                          builder: (_, _, _) => Column(
                            children: [
                              if (audioError != null ||
                                  preparationError != null)
                                MotionEntrance.game(
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Text(
                                      audioError ?? preparationError!,
                                    ),
                                  ),
                                ),
                              Expanded(child: question(displayed, now)),
                            ],
                          ),
                        ),
                      ),
                    )
                  : Stack(
                      key: ValueKey(game.phase),
                      children: [
                        if (game.phase == 'finished')
                          result()
                        else
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 680),
                              child: ListView(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  8,
                                  20,
                                  32,
                                ),
                                children: [
                                  if (game.phase != 'finished' &&
                                      (error != null ||
                                          audioError != null ||
                                          preparationError != null))
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 16),
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: gold.withValues(alpha: .12),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: gold.withValues(alpha: .35),
                                        ),
                                      ),
                                      child: Text(
                                        audioError ??
                                            preparationError ??
                                            error!,
                                        style: const TextStyle(color: gold),
                                      ),
                                    ),
                                  if (game.phase == 'lobby')
                                    ...lobby()
                                  else if (game.phase == 'aborted') ...[
                                    EmptyState(
                                      icon: StudioMark.pause,
                                      title: '这一局先到这里',
                                      subtitle: game.message ?? '重新开局，再听一首。',
                                    ),
                                    FilledButton(
                                      onPressed: leave,
                                      child: const Text('返回选歌'),
                                    ),
                                  ] else
                                    ...preparation(),
                                ],
                              ),
                            ),
                          ),
                        if (game.phase == 'finished' && (me.correct ?? 0) > 0)
                          const Positioned.fill(child: FinishConfetti()),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> preparation() => [
    StudioCover(
      StudioScene.loading,
      borderTint: mint.withValues(alpha: .24),
      child: Column(
        children: [
          Text(
            game.entry.title,
            style: sectionTitle,
            textAlign: TextAlign.center,
          ),
          if (audioError == null && preparationError == null)
            ListWait(
              sessionReady && game.phase == 'loading' ? '等候开场' : '正在准备中…',
              music: true,
            ),
        ],
      ),
    ),
    const SizedBox(height: 22),
    PlayerIdentity(
      nickname: widget.state.nickname,
      avatar: widget.state.avatar,
      onEdit: () => editProfile(context, widget.state),
    ),
  ];

  List<Widget> lobby() => [
    RoomPass(game: game),
    if (snippet)
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          '每次听 ${game.clipSeconds} 秒 · 不限时，可重播',
          style: const TextStyle(color: muted),
        ),
      ),
    const SizedBox(height: 24),
    Row(
      children: [
        Text(
          '已就位 ${game.players.length}/5',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
        ),
        const Spacer(),
        const Text('至少 2 人开局', style: TextStyle(color: muted, fontSize: 12)),
      ],
    ),
    const SizedBox(height: 12),
    for (final p in game.players)
      MotionEntrance.game(
        key: ValueKey(p.uid),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: StudioSurface(
            radius: 18,
            borderColor: p.ready
                ? mint.withValues(alpha: .35)
                : Colors.white.withValues(alpha: .08),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 4,
              ),
              leading: Avatar(p.avatar, ringColor: p.ready ? mint : null),
              title: Text(
                '${p.nickname}${p.uid == uid ? '（你）' : ''}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: p.uid == game.host
                  ? const Text(
                      '房主',
                      style: TextStyle(color: gold, fontSize: 12),
                    )
                  : null,
              trailing: MotionSwap.game(
                child: Container(
                  key: ValueKey(p.ready),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: (p.ready ? mint : muted).withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StudioIcon(
                        p.ready ? StudioMark.ready : StudioMark.wait,
                        color: p.ready ? mint : muted,
                        size: 16,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        p.ready ? '准备好了' : '等待准备',
                        style: TextStyle(
                          color: p.ready ? mint : muted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    const SizedBox(height: 18),
    if ((!sessionReady || playback.bufferedUntil < total) &&
        preparationError == null) ...[
      const ListWait('正在准备中…', music: true),
      const SizedBox(height: 14),
    ],
    OutlinedButton(
      onPressed: busy || !sessionReady
          ? null
          : () => command('ready', {'ready': !me.ready}),
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: me.ready ? mint : surfaceEdge),
      ),
      child: Text(me.ready ? '取消准备' : '我准备好了'),
    ),
    if (game.host == uid) ...[
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed:
            busy ||
                game.players.length < 2 ||
                !game.players.every((p) => p.ready)
            ? null
            : () => command('start'),
        icon: const StudioIcon(StudioMark.play),
        label: const Text('开始这一局'),
      ),
    ],
  ];
  Future<void> replaySnippet() async {
    final round = game.index;
    try {
      await playback.replay();
    } catch (e, stack) {
      if (mounted && game.phase == 'playing' && game.index == round) {
        audioLog(
          'failed',
          stage: 'replay',
          gameId: game.id,
          index: round,
          error: e,
          stack: stack,
        );
        setState(() => audioError = '播放中断，正在自动重试…');
      }
    }
  }

  Widget question(GameSnapshot game, int at) => GameStage(
    clipSeconds: snippet ? game.clipSeconds : null,
    onReplayClip: replaySnippet,
    entry: game.entry,
    portrait: resultPortrait,
    optionArtwork: game.question!.optionArtwork,
    optionArtists: game.question!.optionArtists,
    onLeave: leave,
    online: online,
    total: total,
    index: game.index,
    score: roundScore?.total ?? me.score ?? lastScore,
    streak: roundScore?.streak ?? me.streak ?? lastStreak,
    award: !snippet && game.classicVersion == 3 ? roundScore?.award : null,
    options: game.question!.options,
    selected: roundScore != null
        ? roundScore!.choice
        : pending?.choice ?? me.choice,
    correct: game.question!.correct ?? game.question!.answerKey,
    revealing: roundScore != null || game.phase == 'reveal',
    waiting: game.phase == 'playing' && at < game.startsAt,
    enabled:
        game.phase == 'playing' &&
        at >= game.startsAt &&
        (snippet || at < game.deadline) &&
        !me.answered &&
        pending == null &&
        roundScore == null &&
        audioReady,
    remaining:
        ((at < game.startsAt ? game.startsAt - at : game.deadline - at) / 1000)
            .clamp(0, 10),
    feedback: roundScore == null
        ? (pending == null ? '' : '已锁定')
        : roundScore!.gain > 0
        ? '+${roundScore!.gain.toStringAsFixed(1)}'
        : '',
    detail: roundScore == null
        ? ''
        : '${(roundScore!.award.elapsed / 1000).toStringAsFixed(3)}s',
    track: game.question!.track,
    clip: playback.clipAt(game.index),
    position: playback.player.positionStream,
    onAnswer: answer,
  );

  Widget result() => ChallengeResult(
    game: game,
    player: me,
    nickname: widget.state.nickname,
    avatar: widget.state.avatar,
    previousBest: previousBest,
    rounds: game.rounds.isEmpty
        ? memories.values.toList()
        : [
            for (final (i, round) in game.rounds.indexed)
              RoundMemory.fromResult(round, memories[i]?.track),
          ],
    portrait: resultPortrait,
    board: game.persisted && game.rankingScope != null
        ? resultBoard ??= loadBoard()
        : null,
    shareKey: shareKey,
    onReplay: () => Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => CatalogDetailScreen(
          state: widget.state,
          entry: game.entry,
          room: game.code != null,
          initialMode: game.mode,
          initialSeconds: snippet ? game.clipSeconds : 3,
        ),
      ),
    ),
    onShare: share,
    onEdit: () async {
      await editProfile(context, widget.state);
      if (mounted) setState(() => resultBoard = null);
    },
    onLeaderboard: () async {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => LeaderboardScreen(
            state: widget.state,
            entry: game.entry,
            initialPeriod: 'all',
            classicVersion: game.classicVersion,
          ),
        ),
      );
      if (mounted) setState(() => resultBoard = null);
    },
    onRetrySave: () => command('save'),
    onRetryBoard: () => setState(() => resultBoard = null),
  );
}

class RoomPass extends StatelessWidget {
  final GameSnapshot game;
  const RoomPass({super.key, required this.game});

  @override
  Widget build(BuildContext context) {
    final ready = game.players.where((p) => p.ready).length;
    final allReady = game.players.length >= 2 && ready == game.players.length;
    final status = game.players.length < 2
        ? '等朋友进房'
        : allReady
        ? '全员就绪'
        : '$ready / ${game.players.length} 人已准备';
    return StudioCover(
      StudioScene.room,
      borderTint: (allReady ? mint : gold).withValues(alpha: .35),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: (allReady ? mint : gold).withValues(alpha: .16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: AnimatedSwitcher(
              duration: RiffMotion.duration(context, RiffMotion.quick),
              child: Text(
                status,
                key: ValueKey(status),
                style: TextStyle(
                  color: allReady ? mint : gold,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(game.entry.title, style: sectionTitle),
          const SizedBox(height: 20),
          const Text('房间码', style: TextStyle(color: muted, fontSize: 12)),
          Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SelectableText(
                game.code!,
                style: rushType.copyWith(
                  color: gold,
                  fontSize: 38,
                  letterSpacing: 4,
                ),
              ),
              IconButton.filledTonal(
                tooltip: '复制房间码',
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: game.code!));
                  if (context.mounted) showError(context, '房间码已复制');
                },
                style: IconButton.styleFrom(
                  backgroundColor: panelRaised,
                  foregroundColor: paper,
                ),
                icon: const StudioIcon(StudioMark.copy, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
