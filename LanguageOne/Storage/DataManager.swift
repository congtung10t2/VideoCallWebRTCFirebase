//
//  DataManager.swift
//  LanguageOne
//
//  Created by tùng hoàng on 7/25/20.
//  Copyright © 2020 tung hoang. All rights reserved.
//

import FirebaseFirestore
import FirebaseFirestoreSwift

class Room: NSObject, Codable {
  var room: String
}
typealias RoomId = (id: String, room: Room)

protocol FireBaseRTCProtocol: AnyObject {
  func sendOffer(message: SignalingMessage)
  func createRoom(name: String)
  func joinRoom(by id: String, useHost: Bool)
}

class DataManager: NSObject, FireBaseRTCProtocol {
  static let shared = DataManager()

  private static let messageField = "message"

  private var db: Firestore!
  private var collectRef: CollectionReference?
  private var roomsListener: ListenerRegistration?
  private var offerListener: ListenerRegistration?
  private var candidateListener: ListenerRegistration?

  var roomId: String?
  var isHost = false
  @objc dynamic var listRoom = [String: Room]()

  // MARK: - Setup

  func configurate() {
    db = Firestore.firestore()
    db.settings = FirestoreSettings()
    collectRef = db.collection("rooms")
    roomsListener = collectRef?.addSnapshotListener { [weak self] snapshot, error in
      guard let self = self, let snapshot = snapshot else {
        if let error = error { print("Error fetching rooms: \(error)") }
        return
      }
      // Apply only the changes and publish once, so KVO observers run one update per snapshot.
      var rooms = self.listRoom
      for change in snapshot.documentChanges {
        switch change.type {
        case .added, .modified:
          if let room = try? change.document.data(as: Room.self) {
            rooms[change.document.documentID] = room
          }
        case .removed:
          rooms.removeValue(forKey: change.document.documentID)
        }
      }
      self.listRoom = rooms
    }
  }

  // MARK: - Rooms

  func createRoom(name: String) {
    guard let collectRef = collectRef else { return }
    let docRef = collectRef.document()
    docRef.setData(["room": name]) { [weak self] _ in
      self?.joinRoom(by: docRef.documentID, useHost: true)
    }
    isHost = true
  }

  func joinRoom(by id: String, useHost: Bool = false) {
    roomId = id
    offerListener?.remove()
    candidateListener?.remove()
    guard let roomRef = collectRef?.document(id) else { return }

    // The host waits for a guest's offer; a guest waits for the host's answer.
    offerListener = observeMessages(in: roomRef.collection(useHost ? "offer" : "answer"), firstOnly: true)
    candidateListener = observeMessages(in: roomRef.collection("candidate"), firstOnly: false)
  }

  // MARK: - Signaling

  func sendOffer(message: SignalingMessage) {
    send(message, to: "offer")
  }

  func sendAnswer(message: SignalingMessage, completion: @escaping (Error?) -> Void) {
    send(message, to: "answer", completion: completion)
  }

  func sendCandidate(message: SignalingMessage, completion: @escaping (Error?) -> Void) {
    send(message, to: "candidate", completion: completion)
  }

  /// Decodes a signaling message stored as a JSON string. Returns nil if it is not valid.
  static func decodeSignaling(_ json: String) -> SignalingMessage? {
    guard let data = json.data(using: .utf8) else { return nil }
    do {
      return try JSONDecoder().decode(SignalingMessage.self, from: data)
    } catch {
      print(error)
      return nil
    }
  }

  // MARK: - Private

  /// Posts each newly added message from another device exactly once.
  /// With `firstOnly`, stops after the first one and removes the listener.
  private func observeMessages(in collection: CollectionReference, firstOnly: Bool) -> ListenerRegistration {
    var registration: ListenerRegistration?
    registration = collection.addSnapshotListener { snapshot, error in
      if let error = error {
        print(error)
        return
      }
      guard let snapshot = snapshot else { return }
      for change in snapshot.documentChanges where change.type == .added {
        guard let json = change.document.data()[DataManager.messageField] as? String,
          let message = DataManager.decodeSignaling(json),
          message.senderId != DeviceData.udid else { continue }

        NotificationCenter.default.post(name: AppConfig.Notifications.RTCMessage, object: nil, userInfo: ["message": message])
        if firstOnly {
          registration?.remove()
          return
        }
      }
    }
    return registration!
  }

  private func send(_ message: SignalingMessage, to subcollection: String, completion: ((Error?) -> Void)? = nil) {
    guard let roomId = roomId, let collectRef = collectRef else { return }
    do {
      let data = try JSONEncoder().encode(message)
      guard let json = String(data: data, encoding: .utf8) else { return }
      collectRef.document(roomId).collection(subcollection).addDocument(data: [DataManager.messageField: json]) { error in
        completion?(error)
      }
    } catch {
      print(error)
      completion?(error)
    }
  }
}
