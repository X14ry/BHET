import 'package:dio/dio.dart';

import 'fake_api.dart';
import 'fake_realtime.dart';

/// A small stateful stand-in for the signed-in API (`/me`, `/meta`,
/// `/me/preferences`, `/discovery`, `/interactions`, `/connections`, chat,
/// meetups, venues, safety) and its socket events. The
/// response shapes and the profile-completeness rule copy the real backend
/// (backend/src/modules/profiles/service.js and friends).
class FakeBackend {
  FakeBackend({bool profileComplete = false}) {
    if (profileComplete) {
      displayName = 'Asha';
      gender = 'WOMAN';
      intention = 'FRIENDS';
      areaId = 1;
      interestIds = [1, 2, 3];
    }
    api.realtime = realtime;
    _registerRoutes();
    _registerSocialRoutes();
    _registerAccountRoutes();
  }

  final FakeApi api = FakeApi();

  /// The live connection the app gets (see `pumpApp`).
  final FakeRealtime realtime = FakeRealtime();

  // --- The signed-in user's profile -----------------------------------------
  String? displayName;
  String? gender;
  String? bio;
  String? intention;
  int? areaId;
  bool showArea = true;
  List<int> interestIds = [];
  final List<Map<String, dynamic>> photos = [];
  int _nextPhotoId = 100;

  // --- Preferences ------------------------------------------------------------
  Map<String, dynamic>? savedPreferences;

  // --- Discovery and connections ---------------------------------------------
  /// Cards still to be shown, in order; [pageSize] per page.
  final List<Map<String, dynamic>> cards = [];
  int pageSize = 10;

  /// User ids that liked the signed-in user already (a like back matches).
  final Set<int> likedMe = {};
  final List<Map<String, dynamic>> connections = [];
  int _nextConnectionId = 500;

  /// When set, `POST /interactions` answers with this error.
  FakeResponse? interactionError;

  /// How long `POST /interactions` takes; with a delay the screen redraws
  /// before the answer arrives, as on a real network.
  Duration interactionDelay = Duration.zero;

  static const genders = [
    {'code': 'WOMAN', 'label': 'Woman'},
    {'code': 'MAN', 'label': 'Man'},
    {'code': 'NON_BINARY', 'label': 'Non-binary'},
    {'code': 'OTHER', 'label': 'Another gender'},
    {'code': 'PREFER_NOT_TO_SAY', 'label': 'Prefer not to say'},
  ];

  static const interests = [
    {'id': 1, 'name': 'Football', 'category': 'Sports'},
    {'id': 2, 'name': 'Hiking', 'category': 'Outdoors'},
    {'id': 3, 'name': 'Momo making', 'category': 'Food'},
    {'id': 4, 'name': 'Photography', 'category': 'Arts'},
    {'id': 5, 'name': 'Chess', 'category': 'Games'},
    {'id': 6, 'name': 'Cycling', 'category': 'Sports'},
    {'id': 7, 'name': 'Reading', 'category': 'Arts'},
    {'id': 8, 'name': 'Tea', 'category': 'Food'},
    {'id': 9, 'name': 'Music', 'category': 'Arts'},
    {'id': 10, 'name': 'Yoga', 'category': 'Outdoors'},
    {'id': 11, 'name': 'Coding', 'category': 'Games'},
    {'id': 12, 'name': 'Travel', 'category': 'Outdoors'},
  ];

  static const areas = [
    {'id': 1, 'name': 'Jawalakhel', 'city': 'Lalitpur'},
    {'id': 2, 'name': 'Thamel', 'city': 'Kathmandu'},
    {'id': 3, 'name': 'Lakeside', 'city': 'Pokhara'},
  ];

  List<String> get missing => [
    if (displayName == null) 'displayName',
    if (gender == null) 'gender',
    if (intention == null) 'intention',
    if (interestIds.length < 3 || interestIds.length > 10) 'interests',
    if (areaId == null) 'area',
  ];

  bool get profileComplete => missing.isEmpty;

  Map<String, dynamic> get meJson {
    final area = areas.where((a) => a['id'] == areaId).firstOrNull;
    return {
      'account': {...userJson(), 'emailVerified': true},
      'profile': {
        'displayName': displayName,
        'gender': gender,
        'bio': bio,
        'intention': intention,
        'area': area,
        'showArea': showArea,
      },
      'interests': [
        for (final i in interests)
          if (interestIds.contains(i['id'])) i,
      ],
      'photos': photos,
      'profileComplete': profileComplete,
      'missing': missing,
    };
  }

  Map<String, dynamic> get preferencesJson => savedPreferences == null
      ? {
          'intentionFilter': intention ?? 'ANY',
          'ageMin': 18,
          'ageMax': 99,
          'maxDistanceKm': null,
          'showGender': null,
          'isDefault': true,
        }
      : {...savedPreferences!, 'isDefault': false};

  FakeResponse _profileIncomplete() => FakeResponse.error(
    403,
    'PROFILE_INCOMPLETE',
    'Complete your profile first',
  );

  void _registerRoutes() {
    api
      ..on('GET', '/me', (_) => FakeResponse.data(meJson))
      ..on('PUT', '/me/profile', (request) {
        final body = request.data as Map<String, dynamic>;
        if (body.containsKey('displayName')) {
          displayName = body['displayName'] as String?;
        }
        if (body.containsKey('gender')) gender = body['gender'] as String?;
        if (body.containsKey('bio')) bio = body['bio'] as String?;
        if (body.containsKey('intention')) {
          intention = body['intention'] as String?;
        }
        if (body.containsKey('areaId')) areaId = body['areaId'] as int?;
        if (body.containsKey('showArea')) showArea = body['showArea'] as bool;
        return FakeResponse.data(meJson);
      })
      ..on('PUT', '/me/interests', (request) {
        final ids = (request.data as Map)['interestIds'] as List;
        interestIds = ids.cast<int>();
        return FakeResponse.data(meJson);
      })
      ..on('POST', '/me/photos', (request) {
        final form = request.data as FormData;
        final file = form.files.single;
        final id = _nextPhotoId++;
        final photo = {
          'id': id,
          'url': 'http://10.0.2.2:4000/uploads/${file.value.filename}',
          'position': photos.length + 1,
        };
        photos.add(photo);
        api.on('DELETE', '/me/photos/$id', (_) {
          photos.removeWhere((p) => p['id'] == id);
          _renumberPhotos();
          return const FakeResponse(204);
        });
        return FakeResponse.data(photo, status: 201);
      })
      ..on('PUT', '/me/photos/order', (request) {
        final order = ((request.data as Map)['photoIds'] as List).cast<int>();
        photos.sort(
          (a, b) => order
              .indexOf(a['id'] as int)
              .compareTo(order.indexOf(b['id'] as int)),
        );
        _renumberPhotos();
        return FakeResponse.data(photos);
      })
      ..on('GET', '/meta/genders', (_) => FakeResponse.data(genders))
      ..on('GET', '/meta/interests', (_) => FakeResponse.data(interests))
      ..on('GET', '/meta/areas', (_) => FakeResponse.data(areas))
      ..on('GET', '/me/preferences', (_) => FakeResponse.data(preferencesJson))
      ..on('PUT', '/me/preferences', (request) {
        final current = preferencesJson..remove('isDefault');
        savedPreferences = {
          ...current,
          ...(request.data as Map<String, dynamic>),
        };
        return FakeResponse.data(preferencesJson);
      })
      ..on('GET', '/discovery', (request) {
        if (!profileComplete) return _profileIncomplete();
        final cursor = request.queryParameters['cursor'] as String?;
        final start = cursor == null ? 0 : int.parse(cursor);
        final page = cards.skip(start).take(pageSize).toList();
        final next = start + page.length;
        return FakeResponse(200, {
          'data': page,
          'meta': {'nextCursor': next < cards.length ? '$next' : null},
        });
      })
      ..on('POST', '/interactions', (request) async {
        if (interactionDelay > Duration.zero) {
          await Future<void>.delayed(interactionDelay);
        }
        final error = interactionError;
        if (error != null) return error;
        final body = request.data as Map<String, dynamic>;
        final toUserId = body['toUserId'] as int;
        if (body['type'] == 'LIKE' && likedMe.contains(toUserId)) {
          final card = cards.firstWhere((c) => c['userId'] == toUserId);
          return FakeResponse.data({
            'matched': true,
            'connection': addConnection(card),
          });
        }
        return FakeResponse.data({'matched': false});
      })
      ..on('GET', '/connections', (_) {
        return FakeResponse.data([
          for (final c in connections.reversed)
            {
              'id': c['id'],
              'intention': c['intention'],
              'status': 'ACTIVE',
              'createdAt': c['createdAt'],
              'otherUser': {
                ...c['otherUser'] as Map<String, dynamic>,
                'photoUrl': null,
              }..remove('photos'),
              'lastMessage': c['lastMessage'],
              'unreadCount': c['unreadCount'] ?? 0,
            },
        ]);
      });
  }

  void _renumberPhotos() {
    for (final (index, photo) in photos.indexed) {
      photo['position'] = index + 1;
    }
  }

  /// Adds a connection with the person on [card] and returns its detail JSON
  /// (the `GET /connections/:id` shape).
  Map<String, dynamic> addConnection(
    Map<String, dynamic> card, {
    Map<String, dynamic>? lastMessage,
    int unreadCount = 0,
  }) {
    final id = _nextConnectionId++;
    final detail = <String, dynamic>{
      'id': id,
      'intention': card['intention'],
      'status': 'ACTIVE',
      'createdAt': '2026-11-27T09:30:00.000Z',
      'otherUser': {
        'userId': card['userId'],
        'displayName': card['displayName'],
        'age': card['age'],
        'intention': card['intention'],
        'areaLabel': card['areaLabel'],
        'photos': card['photos'],
      },
      'sharedInterests': card['sharedInterests'],
      'icebreakers': [
        {'id': 1, 'text': 'What is the best momo place near you?'},
        {'id': 2, 'text': 'Which trek is on your list?'},
      ],
    };
    connections.add({
      ...detail,
      'lastMessage': lastMessage,
      'unreadCount': unreadCount,
    });
    api.on('GET', '/connections/$id', (_) => FakeResponse.data(detail));
    _registerConnectionRoutes(id, card['displayName'] as String);
    return detail;
  }
  // --- Chat, meetups and safety (Phase 8) ------------------------------------
  // Shapes and rules follow docs/API.md (Chat, Realtime, Venues, Meetups,
  // Safety). The signed-in user is always id 1.

  static const myId = 1;

  /// Messages per connection, oldest first.
  final Map<int, List<Map<String, dynamic>>> messages = {};
  int _nextMessageId = 1000;

  /// When set, `chat:send` and `POST .../messages` answer with this error.
  Map<String, dynamic>? sendError;

  final List<Map<String, dynamic>> plans = [];
  int _nextPlanId = 900;
  final Set<int> blockedIds = {};
  final List<Map<String, dynamic>> reports = [];
  final List<Map<String, dynamic>> trustedContacts = [];

  // --- Phase 9 ------------------------------------------------------------------
  /// Push tokens registered for the signed-in user.
  final Set<String> deviceTokens = {};

  /// `DELETE /me` succeeds with this password.
  String accountPassword = 'Secret123';
  bool accountDeleted = false;

  static const venues = [
    {
      'id': 1,
      'name': 'Garden of Dreams',
      'category': 'PARK',
      'publicNote': 'Walled public garden with staff on site.',
      'area': {'id': 2, 'name': 'Thamel', 'city': 'Kathmandu'},
    },
    {
      'id': 2,
      'name': 'Patan Museum Cafe',
      'category': 'CAFE',
      'publicNote': 'Courtyard cafe inside the museum.',
      'area': {'id': 1, 'name': 'Jawalakhel', 'city': 'Lalitpur'},
    },
    {
      'id': 3,
      'name': 'Lakeside Library',
      'category': 'LIBRARY',
      'publicNote': null,
      'area': {'id': 3, 'name': 'Lakeside', 'city': 'Pokhara'},
    },
  ];

  static const reportReasons = [
    {'code': 'HARASSMENT', 'label': 'Harassment or bullying'},
    {'code': 'EXPLICIT_CONTENT', 'label': 'Unsolicited explicit content'},
    {'code': 'FAKE_PROFILE', 'label': 'Fake profile'},
    {'code': 'LOCATION_PRESSURE', 'label': 'Pressure to share location'},
    {'code': 'UNDERAGE', 'label': 'May be under 18'},
    {'code': 'SCAM_SPAM', 'label': 'Scam or spam'},
    {'code': 'OTHER', 'label': 'Something else'},
  ];

  Map<String, dynamic>? _connection(int id) =>
      connections.where((c) => c['id'] == id).firstOrNull;

  int _otherOf(int connectionId) =>
      (_connection(connectionId)!['otherUser'] as Map)['userId'] as int;

  FakeResponse _connectionNotFound() =>
      FakeResponse.error(404, 'CONNECTION_NOT_FOUND', 'Connection not found');

  void _registerSocialRoutes() {
    realtime
      ..on('chat:join', (p) => {'connectionId': p['connectionId']})
      ..on('chat:leave', (p) => {'connectionId': p['connectionId']})
      ..on('chat:typing', (_) => {})
      ..on('chat:send', (p) {
        final error = sendError;
        if (error != null) return {'ok': false, 'error': error};
        final result = _store(
          p['connectionId'] as int,
          myId,
          p['body'] as String,
          p['clientId'] as String?,
        );
        return {'message': result.$1, 'created': result.$2};
      })
      ..on('chat:read', (p) {
        final receipt = _markRead(
          p['connectionId'] as int,
          p['upToMessageId'] as int?,
        );
        return {'receipt': receipt};
      });
    // parseAck in the fake: a handler may answer {'ok': false, ...}.
    api
      ..on('GET', '/venues', (request) {
        final areaId = request.queryParameters['areaId'];
        final category = request.queryParameters['category'];
        return FakeResponse.data([
          for (final v in venues)
            if ((areaId == null || (v['area'] as Map)['id'] == areaId) &&
                (category == null || v['category'] == category))
              v,
        ]);
      })
      ..on('GET', '/meetups', (_) {
        final open =
            [
              for (final p in plans)
                if (p['status'] == 'PROPOSED' || p['status'] == 'ACCEPTED')
                  _planJson(p, withOther: true),
            ]..sort(
              (a, b) => (a['scheduledAt'] as String).compareTo(
                b['scheduledAt'] as String,
              ),
            );
        return FakeResponse.data(open);
      })
      ..on(
        'GET',
        '/meta/report-reasons',
        (_) => FakeResponse.data(reportReasons),
      )
      ..on(
        'GET',
        '/me/trusted-contacts',
        (_) => FakeResponse.data(trustedContacts),
      )
      ..on('GET', '/safety/blocks', (_) {
        return FakeResponse.data([
          for (final id in blockedIds)
            {
              'userId': id,
              'displayName': _nameOf(id),
              'blockedAt': '2026-11-27T08:00:00.000Z',
            },
        ]);
      })
      ..on('POST', '/safety/block', (request) {
        final userId = (request.data as Map)['userId'] as int;
        _block(userId);
        return FakeResponse.data({'userId': userId, 'blocked': true});
      })
      ..on('POST', '/safety/report', (request) {
        final body = Map<String, dynamic>.from(request.data as Map);
        reports.add(body);
        final alsoBlock = body['alsoBlock'] == true;
        if (alsoBlock) _block(body['userId'] as int);
        return FakeResponse.data({
          'id': reports.length,
          'status': 'OPEN',
          'blocked': alsoBlock,
        }, status: 201);
      });
  }

  final Map<int, String> _names = {};
  String _nameOf(int userId) => _names[userId] ?? 'User $userId';

  void _block(int userId) {
    blockedIds.add(userId);
    api.on('DELETE', '/safety/block/$userId', (_) {
      blockedIds.remove(userId);
      return const FakeResponse(204);
    });
    for (final c in [...connections]) {
      if ((c['otherUser'] as Map)['userId'] == userId) {
        _endConnection(c['id'] as int, 'BLOCKED');
      }
    }
    cards.removeWhere((c) => c['userId'] == userId);
  }

  void _endConnection(int connectionId, String reason) {
    connections.removeWhere((c) => c['id'] == connectionId);
    for (final p in plans) {
      if (p['connectionId'] == connectionId &&
          (p['status'] == 'PROPOSED' || p['status'] == 'ACCEPTED')) {
        p['status'] = 'CANCELLED';
      }
    }
    realtime.emit('connection:removed', {
      'connectionId': connectionId,
      'reason': reason,
    });
  }

  /// Stores a message (deduplicated by client id, like the server) and
  /// pushes `chat:message` to the app. Returns (message, created).
  (Map<String, dynamic>, bool) _store(
    int connectionId,
    int senderId,
    String body,
    String? clientId,
  ) {
    final list = messages.putIfAbsent(connectionId, () => []);
    final existing = clientId == null
        ? null
        : list.where((m) => m['clientId'] == clientId).firstOrNull;
    if (existing != null) return (existing, false);
    final message = <String, dynamic>{
      'id': _nextMessageId++,
      'connectionId': connectionId,
      'senderId': senderId,
      'body': body,
      'clientId': clientId,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'readAt': null,
    };
    list.add(message);
    final c = _connection(connectionId);
    if (c != null) {
      c['lastMessage'] = {
        'id': message['id'],
        'body': body,
        'senderId': senderId,
        'createdAt': message['createdAt'],
      };
      if (senderId != myId) {
        c['unreadCount'] = (c['unreadCount'] as int? ?? 0) + 1;
      }
    }
    realtime.emit('chat:message', message);
    return (message, true);
  }

  /// The other person writes in [connectionId].
  Map<String, dynamic> receive(int connectionId, String body) =>
      _store(connectionId, _otherOf(connectionId), body, null).$1;

  Map<String, dynamic> _markRead(int connectionId, int? upTo) {
    final now = DateTime.now().toUtc().toIso8601String();
    var newest = 0;
    for (final m in messages[connectionId] ?? const <Map<String, dynamic>>[]) {
      if (m['senderId'] != myId && (upTo == null || (m['id'] as int) <= upTo)) {
        m['readAt'] ??= now;
        newest = m['id'] as int;
      }
    }
    _connection(connectionId)?['unreadCount'] = 0;
    final receipt = {
      'connectionId': connectionId,
      'readerId': myId,
      'upToMessageId': upTo ?? newest,
      'readAt': now,
      'updated': 1,
    };
    realtime.emit('chat:read', receipt);
    return receipt;
  }

  /// The other person read my messages up to [upTo].
  void otherReads(int connectionId, int upTo) {
    final now = DateTime.now().toUtc().toIso8601String();
    for (final m in messages[connectionId] ?? const <Map<String, dynamic>>[]) {
      if (m['senderId'] == myId && (m['id'] as int) <= upTo) {
        m['readAt'] ??= now;
      }
    }
    realtime.emit('chat:read', {
      'connectionId': connectionId,
      'readerId': _otherOf(connectionId),
      'upToMessageId': upTo,
      'readAt': now,
      'updated': 1,
    });
  }

  void _registerConnectionRoutes(int id, String name) {
    _names[_otherOf(id)] = name;
    messages.putIfAbsent(id, () => []);
    api
      ..on('GET', '/connections/$id/messages', (request) {
        if (_connection(id) == null) return _connectionNotFound();
        final limit = request.queryParameters['limit'] as int? ?? 30;
        final before = request.queryParameters['before'] as int?;
        final all = [
          for (final m in messages[id] ?? const <Map<String, dynamic>>[])
            if (before == null || (m['id'] as int) < before) m,
        ];
        final page = all.length > limit ? all.sublist(all.length - limit) : all;
        return FakeResponse(200, {
          'data': page,
          'meta': {'nextBefore': all.length > limit ? page.first['id'] : null},
        });
      })
      ..on('POST', '/connections/$id/messages', (request) {
        if (_connection(id) == null) return _connectionNotFound();
        final error = sendError;
        if (error != null) {
          return FakeResponse.error(
            422,
            error['code'] as String,
            error['message'] as String,
          );
        }
        final body = request.data as Map;
        final result = _store(
          id,
          myId,
          body['body'] as String,
          body['clientId'] as String?,
        );
        return FakeResponse.data(result.$1, status: result.$2 ? 201 : 200);
      })
      ..on('POST', '/connections/$id/read', (request) {
        final body = request.data as Map? ?? const {};
        return FakeResponse.data(_markRead(id, body['upToMessageId'] as int?));
      })
      ..on('DELETE', '/connections/$id', (_) {
        if (_connection(id) != null) _endConnection(id, 'UNMATCHED');
        return const FakeResponse(204);
      })
      ..on('GET', '/connections/$id/meetups', (_) {
        return FakeResponse.data([
          for (final p in plans.reversed)
            if (p['connectionId'] == id) _planJson(p),
        ]);
      })
      ..on('POST', '/connections/$id/meetups', (request) {
        final body = request.data as Map;
        final replaces = body['replacesPlanId'] as int?;
        final open = plans.where(
          (p) => p['connectionId'] == id && p['status'] == 'PROPOSED',
        );
        if (replaces == null && open.isNotEmpty) {
          return FakeResponse.error(
            409,
            'PLAN_PENDING',
            'There is already an open proposal in this chat',
          );
        }
        if (replaces != null) {
          final old = plans.firstWhere((p) => p['id'] == replaces);
          old['status'] = old['proposedBy'] == myId ? 'CANCELLED' : 'DECLINED';
        }
        final plan = _addPlan(
          connectionId: id,
          proposedBy: myId,
          venueId: body['venueId'] as int,
          scheduledAt: DateTime.parse(body['scheduledAt'] as String),
          note: body['note'] as String?,
          parentPlanId: replaces,
        );
        return FakeResponse.data(_planJson(plan), status: 201);
      });
  }

  /// A plan in the store; also registers its own routes.
  Map<String, dynamic> _addPlan({
    required int connectionId,
    required int proposedBy,
    required int venueId,
    required DateTime scheduledAt,
    String? note,
    int? parentPlanId,
    String status = 'PROPOSED',
  }) {
    final id = _nextPlanId++;
    final plan = <String, dynamic>{
      'id': id,
      'connectionId': connectionId,
      'proposedBy': proposedBy,
      'venueId': venueId,
      'scheduledAt': scheduledAt.toUtc().toIso8601String(),
      'note': note,
      'status': status,
      'parentPlanId': parentPlanId,
    };
    plans.add(plan);
    api
      ..on('GET', '/meetups/$id', (_) => FakeResponse.data(_planJson(plan)))
      ..on('PATCH', '/meetups/$id', (request) {
        final action = (request.data as Map)['action'] as String;
        if (!_allowed(plan).contains(action)) {
          return FakeResponse.error(
            409,
            'INVALID_TRANSITION',
            'This plan can no longer be changed that way',
          );
        }
        plan['status'] = switch (action) {
          'ACCEPT' => 'ACCEPTED',
          'DECLINE' => 'DECLINED',
          'CANCEL' => 'CANCELLED',
          _ => 'COMPLETED',
        };
        final json = _planJson(plan);
        realtime.emit('meetup:updated', json);
        return FakeResponse.data(json);
      })
      ..on('GET', '/meetups/$id/share-text', (_) {
        if (plan['status'] != 'ACCEPTED') {
          return FakeResponse.error(
            409,
            'SHARE_NOT_AVAILABLE',
            'Only accepted plans can be shared',
          );
        }
        final venue = venues.firstWhere((v) => v['id'] == plan['venueId']);
        return FakeResponse(
          200,
          'BHET meetup plan (shared for safety)\n'
          'Meeting: ${_nameOf(_otherOf(connectionId))}, someone I met on BHET\n'
          'Where: ${venue['name']}',
        );
      });
    return plan;
  }

  /// The other person proposes a plan (and the app is told).
  Map<String, dynamic> otherProposes(
    int connectionId, {
    int venueId = 1,
    DateTime? at,
    String? note,
    String status = 'PROPOSED',
  }) {
    final plan = _addPlan(
      connectionId: connectionId,
      proposedBy: _otherOf(connectionId),
      venueId: venueId,
      scheduledAt: at ?? DateTime.now().add(const Duration(days: 2)),
      note: note,
      status: status,
    );
    realtime.emit('meetup:updated', _planJson(plan));
    return plan;
  }

  List<String> _allowed(Map<String, dynamic> plan) {
    final c = _connection(plan['connectionId'] as int);
    if (c == null) return const [];
    final mine = plan['proposedBy'] == myId;
    final started = DateTime.parse(plan['scheduledAt'] as String)
        .isBefore(DateTime.now());
    return switch (plan['status']) {
      'PROPOSED' => mine ? ['CANCEL'] : ['ACCEPT', 'DECLINE'],
      'ACCEPTED' => ['CANCEL', if (started) 'COMPLETE'],
      _ => const [],
    };
  }

  Map<String, dynamic> _planJson(
    Map<String, dynamic> plan, {
    bool withOther = false,
  }) {
    final connectionId = plan['connectionId'] as int;
    return {
      'id': plan['id'],
      'connectionId': connectionId,
      'proposedBy': plan['proposedBy'],
      'proposedByMe': plan['proposedBy'] == myId,
      'venue': venues.firstWhere((v) => v['id'] == plan['venueId']),
      'scheduledAt': plan['scheduledAt'],
      'note': plan['note'],
      'status': plan['status'],
      'parentPlanId': plan['parentPlanId'],
      'respondedAt': null,
      'createdAt': '2026-11-27T08:00:00.000Z',
      'allowedActions': _allowed(plan),
      if (withOther && _connection(connectionId) != null)
        'otherUser': {
          'userId': _otherOf(connectionId),
          'displayName': _nameOf(_otherOf(connectionId)),
        },
    };
  }
}

/// Phase 9: trusted contacts, push devices, export and account deletion
/// (docs/API.md -> Trusted contacts, Me, Your data and account).
extension on FakeBackend {
  void _registerAccountRoutes() {
    var nextContactId = 1;
    api
      ..on('POST', '/me/trusted-contacts', (request) {
        final body = Map<String, dynamic>.from(request.data as Map);
        if (trustedContacts.length >= 3) {
          return FakeResponse.error(
            409,
            'TRUSTED_CONTACT_LIMIT',
            'You can save up to 3 trusted contacts',
          );
        }
        final phone = (body['phone'] as String?)?.replaceAll(
          RegExp(r'[\s().-]'),
          '',
        );
        if (phone != null && !RegExp(r'^\+?\d{7,15}$').hasMatch(phone)) {
          return FakeResponse.error(
            422,
            'VALIDATION_ERROR',
            'Some fields are invalid',
            details: [
              {
                'path': 'phone',
                'message': 'Enter a valid phone number, e.g. +977 9812345678',
              },
            ],
          );
        }
        final id = nextContactId++;
        final contact = {
          'id': id,
          'name': body['name'],
          'phone': phone,
          'email': (body['email'] as String?)?.toLowerCase(),
          'createdAt': '2026-11-28T09:00:00.000Z',
        };
        trustedContacts.add(contact);
        api.on('DELETE', '/me/trusted-contacts/$id', (_) {
          trustedContacts.removeWhere((c) => c['id'] == id);
          return const FakeResponse(204);
        });
        return FakeResponse.data(contact, status: 201);
      })
      ..on('POST', '/me/device-token', (request) {
        deviceTokens.add((request.data as Map)['fcmToken'] as String);
        return const FakeResponse(204);
      })
      ..on('DELETE', '/me/device-token', (request) {
        final token = (request.data as Map?)?['fcmToken'] as String?;
        if (token == null) {
          deviceTokens.clear();
        } else {
          deviceTokens.remove(token);
        }
        return const FakeResponse(204);
      })
      ..on('GET', '/me/export', (_) {
        return FakeResponse.data({
          'format': 'bhet-export-v1',
          'exportedAt': '2026-11-28T09:00:00.000Z',
          'account': userJson(),
          'profile': meJson['profile'],
          'interests': meJson['interests'],
          'photos': photos,
          'preferences': preferencesJson,
          'trustedContacts': trustedContacts,
          'devices': const [],
          'interactions': const [],
          'connections': [
            for (final c in connections) {'id': c['id'], 'status': 'ACTIVE'},
          ],
          'messages': [for (final list in messages.values) ...list],
          'meetups': plans,
          'blockedUsers': [
            for (final id in blockedIds) {'userId': id},
          ],
          'reportsFiled': reports,
          'safetyActions': const [],
        });
      })
      ..on('DELETE', '/me', (request) {
        final password = (request.data as Map?)?['password'];
        if (password != accountPassword) {
          return FakeResponse.error(
            400,
            'WRONG_PASSWORD',
            'Password is incorrect',
          );
        }
        accountDeleted = true;
        deviceTokens.clear();
        return const FakeResponse(204);
      });
  }
}

/// A discovery card in the `GET /discovery` shape.
Map<String, dynamic> cardJson(
  int userId,
  String name, {
  String intention = 'FRIENDS',
  String? bio,
  String whyShown = 'Also looking for friends. Also in Lalitpur.',
  List<Map<String, dynamic>>? sharedInterests,
}) => {
  'userId': userId,
  'displayName': name,
  'age': 24,
  'intention': intention,
  'areaLabel': 'Jawalakhel, Lalitpur',
  'distanceBand': 'Within 5 km',
  'photos': <Map<String, dynamic>>[],
  'bio': bio,
  'sharedInterests':
      sharedInterests ??
      [
        {'id': 2, 'name': 'Hiking'},
      ],
  'whyShown': whyShown,
};
