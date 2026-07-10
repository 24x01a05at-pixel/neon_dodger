import 'dart:math';
import 'dart:typed_data';
import 'package:flame/game.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/collisions.dart';
import 'package:flutter/material.dart';
import 'dart:ui' as ui;
import 'dart:html' as html;
import 'dart:web_audio' as audio;

void main() {
  runApp(GameWidget(game: DodgeGame()));
}

enum GameState { startMenu, playing, paused, revivePrompt }
enum ControlType { arrows, tapping }

class DodgeGame extends FlameGame with TapCallbacks, HasCollisionDetection {
  late PlayerBlock player;
  late TextComponent scoreText;
  late TextComponent levelText;
  late TextComponent highScoreText;
  late TextComponent coinsText;
  late TextComponent rCostText;
  late TextComponent controlToggleText;
  late TextComponent muteToggleText;

  late TextComponent shopShieldsText;
  late TextComponent shopSlowdownsText;
  late TextComponent hudShieldButtonText;
  late TextComponent hudSlowButtonText;

  late PositionComponent startMenuLayout;
  late PositionComponent gamePlayingLayout;
  late PositionComponent pauseMenuLayout;
  late PositionComponent reviveMenuLayout;

  late HudArrowButton leftArrow;
  late HudArrowButton rightArrow;
  late InventoryUseButton useShieldButton;
  late InventoryUseButton useSlowdownButton;

  Vector2 targetPosition = Vector2.zero();
  double playerSpeed = 600;
  double obstacleSpawnTimer = 0;
  double powerUpSpawnTimer = 0;

  double score = 0;
  double highScore = 0;
  int coins = 0;
  int currentLevel = 1;
  double lastCoinScoreMilestone = 0;
  int reviveCount = 0;

  double obstacleSpeed = 200;
  double spawnInterval = 1.0;

  int shieldInventory = 0;
  int slowdownInventory = 0;

  double shieldTimer = 0;
  double slowMoTimer = 0;
  bool isShielded = false;
  bool isSlowMo = false;

  double lastPlayerX = 0;
  double stationaryTimer = 0;

  double gridOffset = 0;
  final double gridSpeed = 150;

  ControlType currentControl = ControlType.arrows;
  GameState _state = GameState.startMenu;
  GameState get state => _state;

  audio.AudioContext? audioContext;
  html.AudioElement? bgmPlayer; // Real track player component instance
  bool isMuted = false;

  set state(GameState newState) {
    _state = newState;
    updatePageRouter();
  }

  @override
  Future<void> onLoad() async {
    super.onLoad();

    player = PlayerBlock()
      ..position = Vector2(size.x / 2, size.y - 120)
      ..size = Vector2(50, 50)
      ..anchor = Anchor.center;

    setupUI();
    state = GameState.startMenu;
  }

  void setupUI() {
    const Color neonMagenta = Color(0xFFFF00FF);

    // ----------------------------------------------------
    // 1. PAGE: START MENU INTERFACE & COIN SHOP
    // ----------------------------------------------------
    startMenuLayout = PositionComponent();

    var title = TextComponent(text: 'NEON DODGER', anchor: Anchor.center, position: Vector2(size.x / 2, size.y / 2 - 170), textRenderer: TextPaint(style: const TextStyle(color: Colors.cyanAccent, fontSize: 46, fontWeight: FontWeight.bold, letterSpacing: 4)));

    var menuCoins = TextComponent(text: 'Crystals: 0', anchor: Anchor.center, position: Vector2(size.x / 2, size.y / 2 - 110), textRenderer: TextPaint(style: const TextStyle(color: Colors.amberAccent, fontSize: 20)));
    var menuHighScore = TextComponent(text: 'High Record: 0', anchor: Anchor.center, position: Vector2(size.x / 2, size.y / 2 - 75), textRenderer: TextPaint(style: const TextStyle(color: neonMagenta, fontSize: 20)));

    var startBtn = InteractiveTextButton(
        text: '[ INITIALIZE ENGINE ]',
        position: Vector2(size.x / 2, size.y / 2 - 15),
        fontSize: 24,
        color: Colors.white,
        onPressed: () => startPlayingGame()
    );

    var uploadPhotoBtn = InteractiveTextButton(
        text: '[ UPLOAD CORE AVATAR ]',
        position: Vector2(size.x / 2, size.y / 2 + 35),
        color: Colors.cyanAccent,
        fontSize: 16,
        onPressed: () => pickImageFromLocalFiles()
    );

    var shopTitle = TextComponent(text: '--- CYBER ACCESSORIES PROTOCOL ---', anchor: Anchor.center, position: Vector2(size.x / 2, size.y / 2 + 105), textRenderer: TextPaint(style: const TextStyle(color: neonMagenta, fontSize: 14, fontWeight: FontWeight.bold, letterSpacing: 1.5)));

    shopShieldsText = TextComponent(text: 'Shield Units: 0', anchor: Anchor.center, position: Vector2(size.x / 2 - 110, size.y / 2 + 140), textRenderer: TextPaint(style: const TextStyle(color: Colors.white, fontSize: 15)));
    var buyShieldBtn = InteractiveTextButton(text: '[ BUY PLASMA SHIELD ]', position: Vector2(size.x / 2 - 110, size.y / 2 + 175), fontSize: 14, color: Colors.greenAccent, onPressed: () => buyPowerUp(true));

    shopSlowdownsText = TextComponent(text: 'Time Matrix: 0', anchor: Anchor.center, position: Vector2(size.x / 2 + 110, size.y / 2 + 140), textRenderer: TextPaint(style: const TextStyle(color: Colors.white, fontSize: 15)));
    var buySlowBtn = InteractiveTextButton(text: '[ BUY MATRIX CHIP ]', position: Vector2(size.x / 2 + 110, size.y / 2 + 175), fontSize: 14, color: Colors.blueAccent, onPressed: () => buyPowerUp(false));

    startMenuLayout.addAll([title, menuCoins, menuHighScore, startBtn, uploadPhotoBtn, shopTitle, shopShieldsText, buyShieldBtn, shopSlowdownsText, buySlowBtn]);

    // ----------------------------------------------------
    // 2. PAGE: GAMEPLAY INTERFACE
    // ----------------------------------------------------
    gamePlayingLayout = PositionComponent();
    scoreText = TextComponent(text: 'Score: 0', position: Vector2(20, 20), textRenderer: TextPaint(style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w300)));
    levelText = TextComponent(text: 'Level: 1', position: Vector2(20, 50), textRenderer: TextPaint(style: const TextStyle(color: Colors.yellowAccent, fontSize: 18)));
    highScoreText = TextComponent(text: 'High Score: 0', position: Vector2(20, 75), textRenderer: TextPaint(style: const TextStyle(color: neonMagenta, fontSize: 18)));
    coinsText = TextComponent(text: 'Crystals: 0', position: Vector2(20, 100), textRenderer: TextPaint(style: const TextStyle(color: Colors.amberAccent, fontSize: 18)));

    var pauseBtn = InteractiveTextButton(
        text: '[ PAUSE MENU ]',
        position: Vector2(size.x - 140, 35),
        onPressed: () => triggerPause(),
        fontSize: 16,
        color: Colors.orangeAccent
    );

    leftArrow = HudArrowButton(isLeft: true, position: Vector2(60, size.y - 60));
    rightArrow = HudArrowButton(isLeft: false, position: Vector2(size.x - 60, size.y - 60));

    useShieldButton = InventoryUseButton(isShield: true, position: Vector2(50, size.y - 180), onPressed: () => activateShieldFromInventory());
    hudShieldButtonText = TextComponent(text: 'SHIELD: 0', anchor: Anchor.center, position: Vector2(50, size.y - 215), textRenderer: TextPaint(style: const TextStyle(color: Colors.greenAccent, fontSize: 12, fontWeight: FontWeight.bold)));

    useSlowdownButton = InventoryUseButton(isShield: false, position: Vector2(120, size.y - 180), onPressed: () => activateSlowdownFromInventory());
    hudSlowButtonText = TextComponent(text: 'SLOW: 0', anchor: Anchor.center, position: Vector2(120, size.y - 215), textRenderer: TextPaint(style: const TextStyle(color: Colors.blueAccent, fontSize: 12, fontWeight: FontWeight.bold)));

    gamePlayingLayout.addAll([scoreText, levelText, highScoreText, coinsText, pauseBtn, leftArrow, rightArrow, useShieldButton, hudShieldButtonText, useSlowdownButton, hudSlowButtonText]);

    // ----------------------------------------------------
    // 3. PAGE: SETTINGS / PAUSE OVERLAY
    // ----------------------------------------------------
    pauseMenuLayout = PositionComponent();
    var pBoxBg = RectangleComponent(size: Vector2(320, 340), paint: Paint()..color = Colors.black.withAlpha(220)..style = PaintingStyle.fill, anchor: Anchor.center, position: size / 2);
    var pBorder = RectangleComponent(size: Vector2(320, 340), paint: Paint()..color = Colors.cyanAccent..style = PaintingStyle.stroke..strokeWidth = 2, anchor: Anchor.center, position: size / 2);
    var pTitle = TextComponent(text: 'TERMINAL PAUSED', anchor: Anchor.center, position: Vector2(size.x / 2, size.y / 2 - 125), textRenderer: TextPaint(style: const TextStyle(color: Colors.cyanAccent, fontSize: 24, fontWeight: FontWeight.bold, letterSpacing: 2)));

    var resumeBtn = InteractiveTextButton(text: '1. Resume Stream', position: Vector2(size.x / 2, size.y / 2 - 70), onPressed: () => resumeGame());
    var restartBtn = InteractiveTextButton(text: '2. Reload Instance', position: Vector2(size.x / 2, size.y / 2 - 30), onPressed: () => startPlayingGame());

    controlToggleText = InteractiveTextButton(
        text: 'Input: STEERING WHEEL',
        position: Vector2(size.x / 2, size.y / 2 + 10),
        color: neonMagenta,
        fontSize: 18,
        onPressed: () => toggleControlsSetting()
    );

    muteToggleText = InteractiveTextButton(
        text: 'Audio: MASTER ON',
        position: Vector2(size.x / 2, size.y / 2 + 50),
        color: Colors.yellowAccent,
        fontSize: 18,
        onPressed: () => toggleMuteSetting()
    );

    var exitBtn = InteractiveTextButton(text: '3. Disconnect Core', position: Vector2(size.x / 2, size.y / 2 + 95), onPressed: () => startMenuMode(), color: Colors.redAccent, fontSize: 18);

    pauseMenuLayout.addAll([pBoxBg, pBorder, pTitle, resumeBtn, restartBtn, controlToggleText, muteToggleText, exitBtn]);

    // ----------------------------------------------------
    // 4. PAGE: COIN REVIVE DIALOGUE PROMPT
    // ----------------------------------------------------
    reviveMenuLayout = PositionComponent();
    var rBoxBg = RectangleComponent(size: Vector2(360, 220), paint: Paint()..color = Colors.black.withAlpha(240), position: size / 2, anchor: Anchor.center);
    var rBorder = RectangleComponent(size: Vector2(360, 220), paint: Paint()..color = neonMagenta..style = PaintingStyle.stroke..strokeWidth = 2, position: size / 2, anchor: Anchor.center);
    var rTitle = TextComponent(text: 'RE-INJECT INSTANCE?', anchor: Anchor.center, position: Vector2(size.x / 2, size.y / 2 - 60), textRenderer: TextPaint(style: TextStyle(color: neonMagenta, fontSize: 22, fontWeight: FontWeight.bold, letterSpacing: 1.5)));

    rCostText = TextComponent(text: 'Cost: 250 Crystals', anchor: Anchor.center, position: Vector2(size.x / 2, size.y / 2 - 10), textRenderer: TextPaint(style: const TextStyle(color: Colors.amberAccent, fontSize: 18)));

    var rYesBtn = InteractiveTextButton(text: '[ FORCE INJECT ]', position: Vector2(size.x / 2 - 85, size.y / 2 + 50), fontSize: 18, onPressed: () => attemptRevivePurchase(), color: Colors.greenAccent);
    var rNoBtn = InteractiveTextButton(text: '[ TERMINATE ]', position: Vector2(size.x / 2 + 85, size.y / 2 + 50), fontSize: 18, onPressed: () => finalGameOverProcess(), color: Colors.grey);

    reviveMenuLayout.addAll([rBoxBg, rBorder, rTitle, rCostText, rYesBtn, rNoBtn]);
  }

  // Math synthesizer used explicitly for instant sfx
  void playSynthSound(double frequency, String waveType, double duration) {
    if (isMuted) return;
    try {
      if (audioContext == null) {
        audioContext = audio.AudioContext();
      }
      final osc = audioContext!.createOscillator();
      final gain = audioContext!.createGain();

      osc.type = waveType;
      osc.frequency!.value = frequency;
      gain.gain!.value = 0.15;
      gain.gain!.exponentialRampToValueAtTime(0.001, audioContext!.currentTime! + duration);

      osc.connectNode(gain);
      gain.connectNode(audioContext!.destination!);

      osc.start2(0);
      osc.stop(audioContext!.currentTime! + duration);
    } catch (_) {}
  }

  void toggleMuteSetting() {
    isMuted = !isMuted;
    if (isMuted) {
      muteToggleText.text = 'Audio: MASTER MUTED';
      try {
        bgmPlayer?.muted = true;
      } catch (_) {}
    } else {
      muteToggleText.text = 'Audio: MASTER ON';
      try {
        bgmPlayer?.muted = false;
      } catch (_) {}
      playSynthSound(523.25, 'sine', 0.1);
    }
  }

  void buyPowerUp(bool isShield) {
    if (coins >= 10) {
      coins -= 10;
      if (isShield) {
        shieldInventory++;
      } else {
        slowdownInventory++;
      }
      playSynthSound(587.33, 'triangle', 0.1);
      updateShopLabels();
    }
  }

  void updateShopLabels() {
    shopShieldsText.text = 'Shield Units: $shieldInventory';
    shopSlowdownsText.text = 'Time Matrix: $slowdownInventory';
    hudShieldButtonText.text = 'SHIELD: $shieldInventory';
    hudSlowButtonText.text = 'SLOW: $slowdownInventory';
  }

  void activateShieldFromInventory() {
    if (state == GameState.playing && shieldInventory > 0 && !isShielded) {
      shieldInventory--;
      isShielded = true;
      shieldTimer = 5.0;
      playSynthSound(880.0, 'sawtooth', 0.3);
      updateShopLabels();
    }
  }

  void activateSlowdownFromInventory() {
    if (state == GameState.playing && slowdownInventory > 0 && !isSlowMo) {
      slowdownInventory--;
      isSlowMo = true;
      slowMoTimer = 5.0;
      playSynthSound(330.0, 'triangle', 0.5);
      updateShopLabels();
    }
  }

  void pickImageFromLocalFiles() {
    final html.FileUploadInputElement uploadInput = html.FileUploadInputElement();
    uploadInput.accept = 'image/*';
    uploadInput.click();

    uploadInput.onChange.listen((e) {
      final files = uploadInput.files;
      if (files != null && files.isNotEmpty) {
        final file = files[0];
        final reader = html.FileReader();

        reader.onLoadEnd.listen((e) async {
          final Uint8List bytes = reader.result as Uint8List;
          ui.Codec codec = await ui.instantiateImageCodec(bytes);
          ui.FrameInfo frameInfo = await codec.getNextFrame();
          player.updateCustomSprite(frameInfo.image);
          playSynthSound(523.25, 'sine', 0.1);
        });

        reader.readAsArrayBuffer(file);
      }
    });
  }

  void toggleControlsSetting() {
    playSynthSound(523.25, 'sine', 0.1);
    if (currentControl == ControlType.arrows) {
      currentControl = ControlType.tapping;
      controlToggleText.text = 'Input: CORE TAPPING';
    } else {
      currentControl = ControlType.arrows;
      controlToggleText.text = 'Input: STEERING WHEEL';
    }
    updateArrowVisibility();
  }

  void updateArrowVisibility() {
    if (currentControl == ControlType.tapping || _state != GameState.playing) {
      leftArrow.removeFromParent();
      rightArrow.removeFromParent();
    } else if (currentControl == ControlType.arrows && _state == GameState.playing) {
      if (!leftArrow.isMounted) gamePlayingLayout.add(leftArrow);
      if (!rightArrow.isMounted) gamePlayingLayout.add(rightArrow);
    }
  }

  void updatePageRouter() {
    startMenuLayout.removeFromParent();
    gamePlayingLayout.removeFromParent();
    pauseMenuLayout.removeFromParent();
    reviveMenuLayout.removeFromParent();
    player.removeFromParent();

    if (_state == GameState.startMenu) {
      add(startMenuLayout);
      updateShopLabels();
      for (var child in startMenuLayout.children) {
        if (child is TextComponent) {
          if (child.text.contains('Crystals:')) child.text = 'Crystals: $coins';
          if (child.text.contains('Record:')) child.text = 'High Record: ${highScore.toInt()}';
        }
      }
    } else if (_state == GameState.playing) {
      add(gamePlayingLayout);
      add(player);
      updateArrowVisibility();
      updateShopLabels();
    } else if (_state == GameState.paused) {
      add(gamePlayingLayout);
      add(player);
      add(pauseMenuLayout);
      updateArrowVisibility();
    } else if (_state == GameState.revivePrompt) {
      add(gamePlayingLayout);
      add(reviveMenuLayout);
    }
  }

  void startMenuMode() {
    try {
      bgmPlayer?.pause();
    } catch (_) {}
    state = GameState.startMenu;
    clearAllEnemiesAndPowerups();
  }

  void startPlayingGame() {
    clearAllEnemiesAndPowerups();

    // Configured: Routes your customized Mirostar file straight to the audio context loop channel
    try {
      if (bgmPlayer == null) {
        bgmPlayer = html.AudioElement('assets/audio/mirostar-gaming-game-video-game-music-560338.mp3')
          ..loop = true
          ..volume = 0.4;
      }
      bgmPlayer?.muted = isMuted;
      bgmPlayer?.play();
    } catch (_) {}

    score = 0;
    currentLevel = 1;
    obstacleSpeed = 200;
    spawnInterval = 1.0;
    reviveCount = 0;
    lastCoinScoreMilestone = 0;
    isShielded = false;
    isSlowMo = false;
    shieldTimer = 0;
    slowMoTimer = 0;

    scoreText.text = 'Score: 0';
    levelText.text = 'Level: 1';

    player.position = Vector2(size.x / 2, size.y - 120);
    targetPosition = player.position.clone();
    lastPlayerX = player.position.x;
    player.resetTrail();

    state = GameState.playing;
  }

  void triggerPause() {
    playSynthSound(440.0, 'sine', 0.15);
    try {
      bgmPlayer?.pause();
    } catch (_) {}
    state = GameState.paused;
  }

  void resumeGame() {
    playSynthSound(523.25, 'sine', 0.15);
    try {
      bgmPlayer?.muted = isMuted;
      bgmPlayer?.play();
    } catch (_) {}
    state = GameState.playing;
  }

  @override
  void onTapDown(TapDownEvent event) {
    super.onTapDown(event);
    if (state == GameState.playing && currentControl == ControlType.tapping) {
      if (!(event.localPosition.x >= size.x - 250 && event.localPosition.y <= 60)) {
        targetPosition.x = event.localPosition.x;
      }
    }
  }

  @override
  void update(double dt) {
    super.update(dt);

    gridOffset += (isSlowMo ? gridSpeed * 0.4 : gridSpeed) * dt;
    if (gridOffset >= 40) {
      gridOffset = 0;
    }

    highScoreText.text = 'High Record: ${highScore.toInt()}';
    coinsText.text = 'Crystals: $coins';

    if (state != GameState.playing) return;

    if (currentControl == ControlType.arrows) {
      if (leftArrow.isPressed) {
        player.position.x = max(25.0, player.position.x - (playerSpeed * dt));
        targetPosition.x = player.position.x;
      } else if (rightArrow.isPressed) {
        player.position.x = min(size.x - 25.0, player.position.x + (playerSpeed * dt));
        targetPosition.x = player.position.x;
      }
    } else {
      double distanceX = targetPosition.x - player.position.x;
      if (distanceX.abs() > 4) {
        player.position.x += distanceX.sign * playerSpeed * dt;
      }
    }

    score += dt * 10;
    scoreText.text = 'Score: ${score.toInt()}';

    int runningMilestone = (score / 100).toInt();
    if (runningMilestone > lastCoinScoreMilestone) {
      int milestonesPassed = runningMilestone - (lastCoinScoreMilestone).toInt();
      coins += milestonesPassed * 5;
      lastCoinScoreMilestone = runningMilestone.toDouble();
      playSynthSound(1046.50, 'sine', 0.05);
    }

    int newLevel = runningMilestone + 1;
    if (newLevel != currentLevel) {
      currentLevel = newLevel;
      levelText.text = 'Level: $currentLevel';
      obstacleSpeed = 200 + (currentLevel * 25);
      spawnInterval = max(0.35, 1.0 - (currentLevel * 0.05));
      playSynthSound(659.25, 'triangle', 0.1);
      Future.delayed(const Duration(milliseconds: 100), () => playSynthSound(783.99, 'triangle', 0.2));
    }

    if (isShielded) {
      shieldTimer -= dt;
      if (shieldTimer <= 0) isShielded = false;
    }
    if (isSlowMo) {
      slowMoTimer -= dt;
      if (slowMoTimer <= 0) isSlowMo = false;
    }

    if ((player.position.x - lastPlayerX).abs() < 1.0) {
      stationaryTimer += dt;
      if (stationaryTimer >= 7.0) {
        stationaryTimer = 0;
        add(EnemyObstacle(speed: getCurrentObstacleSpeed(), level: currentLevel)
          ..position = Vector2(player.position.x, -40)
          ..size = Vector2(35, 35));
      }
    } else {
      stationaryTimer = 0;
      lastPlayerX = player.position.x;
    }

    obstacleSpawnTimer += dt;
    if (obstacleSpawnTimer > spawnInterval) {
      obstacleSpawnTimer = 0;
      double randomX = Random().nextDouble() * size.x;
      double customSize = (currentLevel % 7 == 0) ? 75.0 : 35.0;

      add(EnemyObstacle(speed: getCurrentObstacleSpeed(), level: currentLevel)
        ..position = Vector2(randomX, -40)
        ..size = Vector2(customSize, customSize));
    }

    powerUpSpawnTimer += dt;
    if (powerUpSpawnTimer > 12.0) {
      powerUpSpawnTimer = 0;
      if (Random().nextDouble() < 0.4) {
        double randomX = Random().nextDouble() * size.x;
        int typeSelection = Random().nextBool() ? 0 : 1;
        add(PowerUpItem(type: typeSelection)
          ..position = Vector2(randomX, -40)
          ..size = Vector2(30, 30));
      }
    }
  }

  double getCurrentObstacleSpeed() {
    return isSlowMo ? obstacleSpeed * 0.4 : obstacleSpeed;
  }

  void awardDestructionBonus() {
    score += 10;
    playSynthSound(180.0, 'sawtooth', 0.25);
  }

  void processHitObstacle() {
    clearAllEnemiesAndPowerups();
    playSynthSound(90.0, 'square', 0.6);
    leftArrow.isPressed = false;
    rightArrow.isPressed = false;

    state = GameState.revivePrompt;
    int cost = (reviveCount == 0) ? 250 : 500;
    rCostText.text = 'Cost: $cost Crystals';
  }

  void attemptRevivePurchase() {
    int necessaryCost = (reviveCount == 0) ? 250 : 500;
    if (coins >= necessaryCost) {
      coins -= necessaryCost;
      reviveCount++;

      state = GameState.playing;
      isShielded = true;
      shieldTimer = 3.0;

      player.position = Vector2(size.x / 2, size.y - 120);
      targetPosition = player.position.clone();
      player.resetTrail();
      playSynthSound(440.0, 'sine', 0.4);
    } else {
      finalGameOverProcess();
    }
  }

  void finalGameOverProcess() {
    playSynthSound(220.0, 'sine', 0.2);
    if (score > highScore) {
      highScore = score;
    }
    startMenuMode();
  }

  void clearAllEnemiesAndPowerups() {
    final activeEnemies = children.whereType<EnemyObstacle>();
    for (var enemy in activeEnemies) {
      enemy.removeFromParent();
    }
    final activeItems = children.whereType<PowerUpItem>();
    for (var item in activeItems) {
      item.removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    canvas.drawRect(size.toRect(), Paint()..color = const ui.Color(0xFF0D021A));

    final gridPaint = Paint()
      ..color = const ui.Color(0xFF320957)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    double horizontalSpacing = 40;
    for (double x = 0; x < size.x; x += horizontalSpacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.y), gridPaint);
    }

    for (double y = gridOffset; y < size.y; y += 40) {
      canvas.drawLine(Offset(0, y), Offset(size.x, y), gridPaint);
    }

    super.render(canvas);
  }
}

// ----------------------------------------------------
// UI COMPONENTS
// ----------------------------------------------------
class InteractiveTextButton extends TextComponent with TapCallbacks {
  final VoidCallback onPressed;

  InteractiveTextButton({
    required String text,
    required Vector2 position,
    required this.onPressed,
    double fontSize = 22,
    Color color = Colors.white,
  }) : super(
    text: text,
    position: position,
    anchor: Anchor.center,
    textRenderer: TextPaint(style: TextStyle(color: color, fontSize: fontSize, fontWeight: FontWeight.bold, fontFamily: 'Courier')),
  );

  @override
  void onTapDown(TapDownEvent event) {
    onPressed();
  }
}

class HudArrowButton extends PositionComponent with TapCallbacks {
  final bool isLeft;
  bool isPressed = false;
  final Paint _paint = Paint()..color = const Color(0xFF1E0B36)..style = PaintingStyle.fill;
  final Paint _borderPaint = Paint()..color = Colors.cyanAccent.withAlpha(100)..style = PaintingStyle.stroke..strokeWidth = 1.5;

  HudArrowButton({required this.isLeft, required Vector2 position})
      : super(position: position, size: Vector2(65, 65), anchor: Anchor.center);

  @override
  void onTapDown(TapDownEvent event) {
    isPressed = true;
    _paint.color = Colors.cyanAccent.withAlpha(100);
  }

  @override
  void onTapUp(TapUpEvent event) {
    isPressed = false;
    _paint.color = const Color(0xFF1E0B36);
  }

  @override
  void onTapCancel(TapCancelEvent event) {
    isPressed = false;
    _paint.color = const Color(0xFF1E0B36);
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    canvas.drawRRect(RRect.fromRectAndRadius(size.toRect(), const Radius.circular(12)), _paint);
    canvas.drawRRect(RRect.fromRectAndRadius(size.toRect(), const Radius.circular(12)), _borderPaint);

    final path = Path();
    if (isLeft) {
      path.moveTo(size.x * 0.65, size.y * 0.3);
      path.lineTo(size.x * 0.35, size.y * 0.5);
      path.lineTo(size.x * 0.65, size.y * 0.7);
    } else {
      path.moveTo(size.x * 0.35, size.y * 0.3);
      path.lineTo(size.x * 0.7, size.y * 0.5);
      path.lineTo(size.x * 0.35, size.y * 0.7);
    }
    canvas.drawPath(path, Paint()..color = Colors.cyanAccent..style = PaintingStyle.stroke..strokeWidth = 3);
  }
}

class InventoryUseButton extends PositionComponent with TapCallbacks {
  final bool isShield;
  final VoidCallback onPressed;
  late Paint _btnPaint;
  late Paint _borderPaint;

  InventoryUseButton({required this.isShield, required Vector2 position, required this.onPressed})
      : super(position: position, size: Vector2(55, 55), anchor: Anchor.center) {
    _btnPaint = Paint()..color = isShield ? Colors.green.withAlpha(40) : Colors.blue.withAlpha(40);
    _borderPaint = Paint()..color = isShield ? Colors.greenAccent : Colors.blueAccent..style = PaintingStyle.stroke..strokeWidth = 1.5;
  }

  @override
  void onTapDown(TapDownEvent event) {
    onPressed();
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    canvas.drawRRect(RRect.fromRectAndRadius(size.toRect(), const Radius.circular(12)), _btnPaint);
    canvas.drawRRect(RRect.fromRectAndRadius(size.toRect(), const Radius.circular(12)), _borderPaint);

    final paint = Paint()
      ..color = isShield ? Colors.greenAccent : Colors.blueAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    if (isShield) {
      final path = Path()
        ..moveTo(size.x * 0.3, size.y * 0.3)
        ..lineTo(size.x * 0.7, size.y * 0.3)
        ..lineTo(size.x * 0.7, size.y * 0.5)
        ..quadraticBezierTo(size.x * 0.7, size.y * 0.75, size.x * 0.5, size.y * 0.85)
        ..quadraticBezierTo(size.x * 0.3, size.y * 0.75, size.x * 0.3, size.y * 0.5)
        ..close();
      canvas.drawPath(path, paint);
    } else {
      canvas.drawCircle(Offset(size.x / 2, size.y / 2), size.x * 0.22, paint);
      canvas.drawLine(Offset(size.x / 2, size.y / 2), Offset(size.x / 2, size.y * 0.38), paint);
      canvas.drawLine(Offset(size.x / 2, size.y / 2), Offset(size.x * 0.62, size.y / 2), paint);
    }
  }
}

// ----------------------------------------------------
// GAMEPLAY ENTITIES
// ----------------------------------------------------
class PlayerBlock extends PositionComponent with CollisionCallbacks, HasGameReference<DodgeGame> {
  final Paint backupPaint = Paint()..color = Colors.cyanAccent;
  final Paint shieldRingPaint = Paint()
    ..color = Colors.greenAccent
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4;

  ui.Image? _customUiImage;

  final List<Vector2> _historyPositions = [];
  final int _maxTrailLength = 5;

  @override
  Future<void> onLoad() async {
    add(RectangleHitbox());
  }

  void updateCustomSprite(ui.Image uiImage) {
    _customUiImage = uiImage;
  }

  void resetTrail() {
    _historyPositions.clear();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (game.state != GameState.playing) return;

    _historyPositions.insert(0, position.clone());
    if (_historyPositions.length > _maxTrailLength) {
      _historyPositions.removeLast();
    }
  }

  @override
  void render(Canvas canvas) {
    for (int i = 0; i < _historyPositions.length; i++) {
      double pct = 1.0 - (i / _maxTrailLength);
      final trailPaint = Paint()..color = Colors.cyan.withAlpha((pct * 60).toInt());

      canvas.save();
      Vector2 delta = _historyPositions[i] - position;
      canvas.translate(delta.x, delta.y);
      canvas.drawRect(size.toRect(), trailPaint);
      canvas.restore();
    }

    if (_customUiImage != null) {
      canvas.drawImageRect(
        _customUiImage!,
        Rect.fromLTWH(0, 0, _customUiImage!.width.toDouble(), _customUiImage!.height.toDouble()),
        size.toRect(),
        Paint(),
      );
    } else {
      canvas.drawRect(size.toRect(), backupPaint);
    }

    if (game.isShielded) {
      canvas.drawCircle(
        Offset(size.x / 2, size.y / 2),
        size.x * 0.85,
        shieldRingPaint,
      );
    }
  }
}

class EnemyObstacle extends PositionComponent with CollisionCallbacks, HasGameReference<DodgeGame> {
  final Paint _paint = Paint()..color = const Color(0xFFFF0055);
  final double speed;
  final int level;

  EnemyObstacle({required this.speed, required this.level});

  @override
  Future<void> onLoad() async {
    add(RectangleHitbox());
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (game.state != GameState.playing) return;
    position.y += speed * dt;

    if (position.y > game.size.y + 100) {
      removeFromParent();
    }
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (other is PlayerBlock && game.state == GameState.playing) {
      if (game.isShielded) {
        removeFromParent();
        game.awardDestructionBonus();
      } else {
        game.processHitObstacle();
      }
    }
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    canvas.drawRect(size.toRect(), _paint);
    canvas.drawRect(size.toRect().deflate(3), Paint()..color = Colors.black45);
  }
}

class PowerUpItem extends PositionComponent with CollisionCallbacks, HasGameReference<DodgeGame> {
  final int type;
  late Paint _paint;

  PowerUpItem({required this.type}) {
    _paint = Paint()..color = (type == 0) ? Colors.greenAccent : Colors.blueAccent;
  }

  @override
  Future<void> onLoad() async {
    add(CircleHitbox());
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (game.state != GameState.playing) return;
    position.y += 200 * dt;

    if (position.y > game.size.y + 50) {
      removeFromParent();
    }
  }

  @override
  void onCollisionStart(Set<Vector2> intersectionPoints, PositionComponent other) {
    super.onCollisionStart(intersectionPoints, other);
    if (other is PlayerBlock) {
      game.playSynthSound(880.0, 'sine', 0.15);
      if (type == 0) {
        game.shieldInventory++;
      } else {
        game.slowdownInventory++;
      }
      game.updateShopLabels();
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    canvas.drawRRect(RRect.fromRectAndRadius(size.toRect(), const Radius.circular(6)), _paint);
    canvas.drawRRect(RRect.fromRectAndRadius(size.toRect().deflate(3), const Radius.circular(4)), Paint()..color = Colors.white70);
  }
}