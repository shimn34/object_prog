//server

import processing.net.*;
import java.util.HashMap;
import java.util.HashSet;
import java.util.ArrayList;
import java.util.Map;
Server server;
HashMap<String, Client> clients;
HashMap<String, PlayerInfo> playerInfoMap;
HashSet<Client> newClients;
int idCounter = 0;
int WORLD_WIDTH = 1000;
int WORLD_HEIGHT = 1000;
void setup() {
  //size(800, 600);
  server = new Server(this, 12345);  // ポート番号は任意に変更可能
  clients = new HashMap<String, Client>();
  playerInfoMap = new HashMap<String, PlayerInfo>();
  newClients = new HashSet<Client>();
  println("Server started on port 12345");
}
void draw() {
  listenForClients();
  //broadcastGameState(); 多分この関数はいらないのではないか。
}

void listenForClients() {
  Client thisClient = server.available();
  if (thisClient != null) {
    // クライアントが初めて接続してきた場合のみ処理
    if (!clients.containsValue(thisClient)) {
      println("Yes");
      String id = "player" + (idCounter++);
      clients.put(id, thisClient); // idとClientを紐づけ
      float x = random(WORLD_WIDTH);
      float y = random(WORLD_HEIGHT);
      playerInfoMap.put(id, new PlayerInfo(x, y, id)); // 位置情報なども初期化
      println("New connection: " + thisClient.ip() + " assigned id: " + id);
      // クライアントにid, x, yを送信
      String initMsg = "INIT " + id + " " + x + " " + y + "\n";
      thisClient.write(initMsg);
    }

    String msg = thisClient.readStringUntil('\n');
    //println("msg : " + msg + "\n");
    if (msg != null) {
      msg = msg.trim();
      handleMessage(thisClient, msg);
    }
  }
}

void handleMessage(Client sender, String msg) {
  String senderId = getClientId(sender);
  msg = msg.trim();
  println("senderId : " + senderId + " : ");
  println("msg0 : " + msg);
  if (msg.equals("Hello")) return;

  if (msg.startsWith("POS")) {
    println("----");
    ArrayList<String> deadClients = new ArrayList<String>();

    for (String id : clients.keySet()) {
      if (!id.equals(senderId)) {
        Client c = clients.get(id);
        try {
          if (c != null && c.active() && c.output != null) {
            println("To " + id);
            c.write(msg + "\n");
          } else {
            // 死んだクライアントとして記録
            deadClients.add(id);
          }
        } catch (Exception e) {
          println("Error relaying Pos to client " + id + ": " + e.getMessage());
          deadClients.add(id);
        }
      }
    }

    // 死んだクライアントがいれば、他のクライアントに通知
    for (String deadId : deadClients) {
      println("Client " + deadId + " is considered dead.");
      String deadMsg = "DEAD," + deadId + "\n";
      for (String id : clients.keySet()) {
        if (!id.equals(deadId)) {
          Client c = clients.get(id);
          try {
            if (c != null && c.active() && c.output != null) {
              c.write(deadMsg);
            }
          } catch (Exception e) {
            println("Error notifying death to client " + id + ": " + e.getMessage());
          }
        }
      }
    }
  }
}


String getClientId(Client client) {
  for (String id : clients.keySet()) {
    if (clients.get(id) == client) return id;
  }
  return null;
}
class PlayerInfo {
  String id;
  String name;
  ArrayList<PVector> body;

  // フル情報を与えるコンストラクタ（既存）
  PlayerInfo(String id, String name, ArrayList<PVector> body) {
    this.id = id;
    this.name = name;
    this.body = body;
  }

  // x, y, id だけを指定する簡易版（新規）
  PlayerInfo(float x, float y, String id) {
    this.id = id;
    this.name = "";
    this.body = new ArrayList<PVector>();
    this.body.add(new PVector(x, y));
  }
}
