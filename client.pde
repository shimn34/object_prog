//client

import processing.net.*;
import java.util.HashSet;
final int WORLD_WIDTH = 1000;
final int WORLD_HEIGHT = 1000;
final int BORDER_THICKNESS = 1000;
final int ESA_COUNT = 100;
boolean isGameOver = false;
float hexRadius = 30;  // 六角形の半径
float hexHeight, hexWidth, hexVert, hexHoriz;
String[] Names = {
  "Smith", "Johnson", "Williams", "Brown", "Jones", "Garcia", "Miller",
  "Davis", "Rodriguez", "Martinez", "Hernandez", "Lopez", "Gonzalez",
  "Wilson", "Anderson", "Thomas", "Taylor", "Moore", "Jackson", "Martin",
  "Lee", "Perez", "Thompson", "White", "Harris", "Sanchez", "Clark", "Ramirez",
  "Lewis", "Robinson"};
String myName = "";
// Client.pde
ClientNetwork client;
Player player;
float spacingFactor = 2.3;
ArrayList<Food> foods;
boolean isBoosting = false;
int boostStartTime = 0;
int boostDuration = 1000; // ブースト時間 (ms)
// モード管理
final int TITLE = 0;
final int GAME = 1;
int mode = TITLE;
// ボタン座標
int buttonX, buttonY, buttonW, buttonH;
int lastSentTime = 0;       // 最後に送信した時刻
int sendInterval = 1000;    // 送信間隔（ミリ秒）＝1秒


void setup() {
  size(800, 600);
  textAlign(CENTER, CENTER);
  rectMode(CENTER);
  //スタート画面
  buttonW = 200;
  buttonH = 60;
  buttonX = width / 2;
  buttonY = height / 2 + 100;
  client = new ClientNetwork(this, "192.168.68.65", 12345);
  //colorMode(HSB, 360, 255, 255, 255);
  // 六角形のサイズ計算
  hexHeight = sqrt(3) * hexRadius;
  hexWidth = 2 * hexRadius;
  hexVert = hexHeight * spacingFactor;
  hexHoriz = 3.0/4.0 * hexWidth;
  myName = Names[int(random(Names.length))];
  // ｺﾞｱｲｻﾂ
  client.client.write("HELLO");
  // ==== INITメッセージを待って受け取る処理 ====
  while (client.client.available() <= 0) {
    delay(10); // メッセージが届くのを待つ（ブロッキング）
    println("waiting");
  }
  String initMsg = client.client.readStringUntil('\n');
  if (initMsg != null && initMsg.startsWith("INIT")) {
    String[] parts = initMsg.trim().split(" ");
    if (parts.length == 4) {
      String id = parts[1];
      float x = float(parts[2]);
      float y = float(parts[3]);

      // プレイヤーの id と位置を設定
      player = new Player(id, x, y);
      println("Received INIT: id=" + id + ", x=" + x + ", y=" + y);

      //
      client.myId = id;
    }
  }

  //
  foods = new ArrayList<Food>();
  for (int i = 0; i < ESA_COUNT; i++) {
    foods.add(new Food(random(WORLD_WIDTH), random(WORLD_HEIGHT)));
  }
}
void draw() {
  if (mode == TITLE) {
    drawTitleScreen();
  } else if (mode == GAME) {
    drawGameScreen();
  }
}
// ClientNetwork.pde
class ClientNetwork {
  Client client;
  HashMap<String, PlayerState> otherPlayers;
  HashSet<String> deadPlayers;  // ← 死亡プレイヤー記録
  String myId = "me";

  ClientNetwork(PApplet parent, String ip, int port) {
    client = new Client(parent, ip, port);
    otherPlayers = new HashMap<String, PlayerState>();
    deadPlayers = new HashSet<String>();  // 初期化
  }

  void sendPosition(String id, String name, ArrayList<PVector> body, float radius) {
    StringBuilder msg = new StringBuilder();
    msg.append("POS,").append(id).append(",").append(name).append(",");
    msg.append(body.size()).append(",").append(radius); // ← radiusを追加
    for (PVector p : body) {
      msg.append(",").append(p.x).append(",").append(p.y);
    }
    msg.append("\n");
    client.write(msg.toString());
  }

  void receiveState() {
    // 他プレイヤーの状態を更新する一時マップ（必要なら使用）
    // ※サーバーからのPOSが複数プレイヤー分まとめて1行で来る場合は、このマップに蓄積して最後にotherPlayersに適用します。
    // 今回は逐次更新するので必須ではない
    // HashMap<String, PlayerState> updatedPlayers = new HashMap<String, PlayerState>();

    while (client.available() > 0) {
      String msg = client.readStringUntil('\n');
      if (msg == null) break;
      msg = msg.trim();
      println("msg : " + msg);
      if (msg.startsWith("POS")) {
        // メッセージ形式: "POS,<id>,<name>,<count>,<radius>,x1,y1,x2,y2,..."
        String[] tokens = split(msg, ',');
        if (tokens.length < 5) {
          // フォーマット不正（必要なトークン数が不足）場合は無視
          continue;
        }
        int i = 1;  // トークン0は"POS"
        while (i < tokens.length) {
          String id   = tokens[i++];
          String name = tokens[i++];
          int count   = int(tokens[i++]);
          float radius = float(tokens[i++]);
          // 座標列を取得
          ArrayList<PVector> body = new ArrayList<PVector>();
          for (int j = 0; j < count && i + 1 < tokens.length; j++) {
            float x = float(tokens[i++]);
            float y = float(tokens[i++]);
            body.add(new PVector(x, y));
          }
          // 自分自身でも死亡者でもないプレイヤーのみ更新
          if (!id.equals(myId) && !deadPlayers.contains(id)) {
            // 他プレイヤーリストを更新（既存なら上書き、新規なら追加）
            otherPlayers.put(id, new PlayerState(name, body, radius));
          }
        }
        // ※もしサーバーのPOSメッセージが「現在生存している全プレイヤー」を常に含む仕様であれば、
        //    ここでupdatedPlayersに含まれていない古いプレイヤーをotherPlayersから削除する処理を入れることも検討できます。
        //    （ただし、deadPlayersで管理しているため、現状は明示的な削除メッセージが来ない限り残す形でも問題ありません）
      } else if (msg.startsWith("DEAD")) {
        // "DEAD,<id>"形式のメッセージ処理
        String[] parts = split(msg, ',');
        if (parts.length >= 2) {
          String deadId = parts[1];
          println("Player " + deadId + " has died.");
          otherPlayers.remove(deadId);   // 表示リストから削除
          deadPlayers.add(deadId);       // 死亡プレイヤーとして記録（以降無視）
        }
      }
    }
  }


  void parseState(String msg) {
    String[] tokens = split(msg, ',');
    HashMap<String, PlayerState> nextPlayers = new HashMap<String, PlayerState>();  // 一時保存用

    int i = 1;
    while (i + 4 <= tokens.length) { // radiusぶん+1
      String id = tokens[i++];
      String name = tokens[i++];
      int count = int(tokens[i++]);
      float radius = float(tokens[i++]);

      ArrayList<PVector> body = new ArrayList<PVector>();
      for (int j = 0; j < count && i + 1 < tokens.length; j++) {
        float x = float(tokens[i++]);
        float y = float(tokens[i++]);
        body.add(new PVector(x, y));
      }

      // 自分でも死者でもないプレイヤーだけ追加
      if (!id.equals(myId) && !deadPlayers.contains(id)) {
        nextPlayers.put(id, new PlayerState(name, body, radius));
      }
    }

    otherPlayers = nextPlayers;  // 更新
  }

  void displayOtherPlayers() {
  textAlign(CENTER, BOTTOM);
  textSize(14);
  for (PlayerState state : otherPlayers.values()) {
    float r = state.radius;
    if (r < 6) r = 6;

    ArrayList<PVector> body = state.body;
    if (body.isEmpty()) continue;

    // 本体描画
    fill(255, 0, 0);
    for (PVector p : body) {
      ellipse(p.x, p.y, r, r);
    }

    // ==== 目の描画 ====
    PVector head = body.get(0);
    PVector dir = PVector.sub(body.get(0), body.size() > 1 ? body.get(1) : body.get(0)).normalize();
    PVector sideOffset = new PVector(-dir.y, dir.x).mult(r * 0.3);
    PVector forwardOffset = dir.copy().mult(r * 0.2);
    PVector eye1 = PVector.add(head, sideOffset.copy().add(forwardOffset));
    PVector eye2 = PVector.add(head, sideOffset.copy().mult(-1).add(forwardOffset));

    noStroke();
    fill(255);  // 白目
    ellipse(eye1.x, eye1.y, r * 0.4, r * 0.4);
    ellipse(eye2.x, eye2.y, r * 0.4, r * 0.4);

    fill(0);  // 黒目（瞳孔）
    PVector pupilOffset = dir.copy().mult(r * 0.1);
    ellipse(eye1.x + pupilOffset.x, eye1.y + pupilOffset.y, r * 0.2, r * 0.2);
    ellipse(eye2.x + pupilOffset.x, eye2.y + pupilOffset.y, r * 0.2, r * 0.2);

    // ==== 衝突判定 ====
    for (PVector p : body) {
      if (!player.snake.body.isEmpty()) {
        PVector myHead = player.snake.body.get(0);
        float d = dist(myHead.x, myHead.y, p.x, p.y);
        float myR = player.snake.radius;
        if (d < (myR + r) / 2) {
          isGameOver = true;
        }
      }
    }

    // ==== 名前表示 ====
    fill(255);
    text(state.name, head.x, head.y - r - 5);
  }
}

  class PlayerState {
    String name;
    ArrayList<PVector> body;
    float radius;

    PlayerState(String name, ArrayList<PVector> body, float radius) {
      this.name = name;
      this.body = body;
      this.radius = radius;
    }
  }
}

void drawWorldBackground() {
  background(20);
  // 六角形タイル描画
  stroke(0);         // 黒色の線
  strokeWeight(5);   // 線の太さ（お好みで変更可能）
  fill(100); // 濃紺
  for (float x = 0; x < WORLD_WIDTH + hexRadius; x += hexHoriz) {
    for (float y = 0; y < WORLD_HEIGHT + hexRadius; y += hexVert) {
      float yOffset = ((int)(x / hexHoriz)) % 2 == 0 ? 0 : hexVert / 2;
      drawHexagon(x, y + yOffset, hexRadius);
    }
  }
  // ワールド外（赤背景）
  rectMode(CORNER);
  noStroke();
  fill(80, 0, 0, 200); // 濃赤色
  rect(-BORDER_THICKNESS, -BORDER_THICKNESS,
    WORLD_WIDTH + 2 * BORDER_THICKNESS, BORDER_THICKNESS); // 上
  rect(-BORDER_THICKNESS, WORLD_HEIGHT,
    WORLD_WIDTH + 2 * BORDER_THICKNESS, BORDER_THICKNESS); // 下
  rect(-BORDER_THICKNESS, 0, BORDER_THICKNESS, WORLD_HEIGHT); // 左
  rect(WORLD_WIDTH, 0, BORDER_THICKNESS, WORLD_HEIGHT); // 右
}
void drawHexagon(float cx, float cy, float r) {
  beginShape();
  for (int i = 0; i < 6; i++) {
    float angle = TWO_PI / 6 * i + PI / 6;
    float x = cx + cos(angle) * r;
    float y = cy + sin(angle) * r;
    vertex(x, y);
  }
  endShape(CLOSE);
}
// Player.pde
class Player {
  String id;
  Snake snake;
  Player(String id, float x, float y) {
    this.id = id;
    this.snake = new Snake(x, y);
  }
  void update() {
    snake.update();
  }
  void display() {
    snake.display();
  }
}
//Snake.pde
class Snake {
  ArrayList<PVector> body;
  PVector head;
  float speed = 1.3;
  int len = 10;
  float radius = 20;
  int lastBoostLossTime = 0;  // 最後にスコアを減らした時刻
  Snake(float x, float y) {
    head = new PVector(x, y);
    body = new ArrayList<PVector>();
    body.add(head.copy());
  }
  void update() {
    // 長さに応じた太さ
    radius = 20 + (len - 10) * 0.5;  // 10からスタート、lenが増えるごとに半径0.5増加
    // スムーズな進行方向補間
    PVector target = new PVector(mouseX - width / 2, mouseY - height / 2);
    target.normalize();
    PVector currentDir = PVector.sub(head, body.get(0)).normalize();
    PVector dir = PVector.lerp(currentDir, target, 0.1);
    dir.normalize().mult(speed);
    head.add(dir);
    if (PVector.dist(head, body.get(0)) > radius * 0.3) {
      body.add(0, head.copy());
    }
    while (body.size() > len) {
      body.remove(body.size() - 1);
    }
    if (head.x < 0 || head.x > WORLD_WIDTH || head.y < 0 || head.y > WORLD_HEIGHT) {
      isGameOver = true;
    }
  }
  void grow() {
    len += 1;
  }
  void display() {
    stroke(0, 50);
    strokeWeight(2);
    fill(120, 200, 80);
    //頭以外の体の部分
    for (int i = body.size() - 1; i >= 1; i--) {
      PVector p = body.get(i);
      ellipse(p.x, p.y, radius, radius);
    }
    PVector headPos = body.get(0);
    //頭
    ellipse(headPos.x, headPos.y, radius, radius);
    pushMatrix();
    translate(headPos.x, headPos.y);
    // 進行方向
    PVector dir = PVector.sub(body.get(0), body.size() > 1 ? body.get(1) : body.get(0)).normalize();
    PVector sideOffset = new PVector(-dir.y, dir.x).mult(radius * 0.3);
    PVector forwardOffset = dir.copy().mult(radius * 0.2);
    PVector eye1 = sideOffset.copy().add(forwardOffset);
    PVector eye2 = sideOffset.copy().mult(-1).add(forwardOffset);
    noStroke();
    fill(255);  // 白目
    ellipse(eye1.x, eye1.y, radius * 0.4, radius * 0.4);
    ellipse(eye2.x, eye2.y, radius * 0.4, radius * 0.4);
    fill(0);  // 黒目（少し前にずらす）
    PVector pupilOffset = dir.copy().mult(radius * 0.1);
    ellipse(eye1.x + pupilOffset.x, eye1.y + pupilOffset.y, radius * 0.2, radius * 0.2);
    ellipse(eye2.x + pupilOffset.x, eye2.y + pupilOffset.y, radius * 0.2, radius * 0.2);
    popMatrix();
  }
  boolean eats(Food f) {
    return PVector.dist(head, f.getPosition()) < radius / 2 + 5;
  }
}
// Food.pde
class Food {
  PVector basePos;  // 中心位置（固定）
  float offsetX = 0;
  float offsetY = 0;
  color c;
  Food(float x, float y) {
    basePos = new PVector(x, y);
    c = color(random(360), 255, 255);  // HSBで鮮やかな色
  }
  void display() {
    float time = millis() / 1000.0;
    // 微小な動き（ふわふわ）
    offsetX = sin(time * 2 + basePos.x) * 3;
    offsetY = cos(time * 2 + basePos.y) * 3;
    PVector pos = PVector.add(basePos, new PVector(offsetX, offsetY));
    pushStyle();
    colorMode(HSB, 360, 255, 255, 255);
    noStroke();
    // 外側のグロー効果（透明な外円）
    fill(hue(c), saturation(c), brightness(c), 60);
    ellipse(pos.x, pos.y, 20, 20);
    // 内側（本体）
    fill(c);
    ellipse(pos.x, pos.y, 10, 10);
    popStyle();
  }
  PVector getPosition() {
    return PVector.add(basePos, new PVector(offsetX, offsetY));
  }
}
void drawTitleScreen() {
  // タイトルテキスト
  fill(100, 255, 100);
  textSize(64);
  text("slither.io", width / 2, height / 2 - 100);
  // 説明文
  textSize(24);
  fill(200, 150, 255);
  text("Eat to grow longer!", width / 2, height / 2 - 40);
  // Playボタン
  if (isMouseOverButton()) {
    fill(100, 255, 100);
  } else {
    fill(50, 200, 50);
  }
  rect(buttonX, buttonY, buttonW, buttonH, 20);
  fill(0);
  textSize(32);
  text("Play", buttonX, buttonY);
  // footer
  fill(150);
  textSize(14);
  text("privacy - contact", width / 2, height - 30);
}
void drawGameScreen() {
  fill(255);
  textSize(32);
  text("ゲーム画面！ここにゲームを実装", width / 2, height / 2);
  //
  if (isGameOver) {
    background(0);
    fill(255, 0, 0);
    textAlign(CENTER, CENTER);
    textSize(32);
    text("Game Over", width/2, height/2);
    noLoop();
    return;
  }
  background(255);
  // カメラの平行移動
  //translate(width/2 - player.snake.head.x, height/2 - player.snake.head.y);
  // draw() 内の translate() の前に追加
  float zoom = map(player.snake.radius, 20, 60, 1.2, 0.5);  // 小さいとズームイン、大きいとズームアウト
  translate(width/2, height/2);  // 原点を画面中央に
  scale(zoom);                   // スケーリング
  translate(-player.snake.head.x, -player.snake.head.y);  // 蛇の頭を中央に
  //背景
  drawWorldBackground();
  // 描画処理
  // 1秒に1回だけ送信
  println("clientId : " + client.myId);
  if (millis() - lastSentTime >= sendInterval) {
    client.sendPosition(client.myId, myName, player.snake.body, player.snake.radius);
    lastSentTime = millis();
  }
  //client.sendPosition(client.myId, myName, player.snake.body);
  client.receiveState();
  player.update();
  player.display();
  client.displayOtherPlayers();
  // 食べ物の更新と表示
  for (int i = foods.size() - 1; i >= 0; i--) {
    Food f = foods.get(i);
    if (player.snake.eats(f)) {
      player.snake.grow();
      foods.remove(i);
      foods.add(new Food(random(WORLD_WIDTH), random(WORLD_HEIGHT))); // 食べたら再生成
    }
  }
  for (Food f : foods) {
    f.display();
  }
  // ブースト時間の管理
  // ブースト処理（マウス押しっぱなしなら加速）
  if (mousePressed && player.snake.len > 10) {
    isBoosting = true;
    player.snake.speed = 3.3;
    int now = millis();
    if (now - player.snake.lastBoostLossTime > 500) {
      player.snake.len -= 1;
      player.snake.lastBoostLossTime = now;
    }
  } else {
    isBoosting = false;
    player.snake.speed = 1.3;
  }
  // スコア表示
  resetMatrix(); // カメラの移動と拡大縮小をリセット
  fill(255);
  textSize(20);
  textAlign(LEFT, TOP);
  text("Score: " + player.snake.len, 10, 10);
  //println(-player.snake.head.x, -player.snake.head.y);
}
void mousePressed() {
  if (mode == TITLE && isMouseOverButton()) {
    mode = GAME;
  }
}
boolean isMouseOverButton() {
  return mouseX > buttonX - buttonW/2 &&
    mouseX < buttonX + buttonW/2 &&
    mouseY > buttonY - buttonH/2 &&
    mouseY < buttonY + buttonH/2;
}
