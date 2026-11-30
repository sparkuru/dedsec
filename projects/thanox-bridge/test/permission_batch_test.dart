import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:thanox_bridge/permission_batch.dart';

const camera = 26;
const microphone = 27;
const vibration = 3;
const allow = 'ALLOW_ALWAYS';
const deny = 'DENY';
const ignore = 'IGNORE';

BatchTarget target({String? token = 'install', int uid = 10123}) => BatchTarget(
  packageName: 'dev.test.target',
  userId: 0,
  uid: uid,
  identityToken: token,
);

BatchOperation operation(
  int code,
  String state, {
  String? name,
  List<String>? allowedStates,
}) => BatchOperation(
  code: code,
  name:
      name ??
      switch (code) {
        camera => 'CAMERA',
        microphone => 'RECORD_AUDIO',
        _ => 'VIBRATE',
      },
  permission: switch (code) {
    camera => 'android.permission.CAMERA',
    microphone => 'android.permission.RECORD_AUDIO',
    _ => 'android.permission.VIBRATE',
  },
  runtime: code != vibration,
  state: state,
  allowedStates:
      allowedStates ?? (code == vibration ? [allow, ignore] : [allow, deny]),
);

BatchSnapshot snapshot(
  Map<int, String> states, {
  String? token = 'install',
  String? serviceError,
  int? changedName,
  int? disallowed,
}) => BatchSnapshot(
  target: target(token: token),
  serviceError: serviceError,
  operations: [
    for (final entry in states.entries)
      operation(
        entry.key,
        entry.value,
        name: changedName == entry.key ? 'CHANGED' : null,
        allowedStates: disallowed == entry.key ? [] : null,
      ),
  ],
);

BatchWriteResult response(String mode, {String? observed, bool? matched}) =>
    BatchWriteResult(
      requestedState: mode,
      observedState: observed ?? mode,
      matched: matched ?? (observed == null || observed == mode),
    );

const choices = [
  BatchChoice(code: camera, mode: allow),
  BatchChoice(code: microphone, mode: allow),
];

void main() {
  test(
    'mixed changes run sequentially and require a final full snapshot',
    () async {
      final states = {camera: deny, vibration: allow};
      final initial = snapshot(states);
      final events = <String>[];
      final updates = <List<BatchItemResult>>[];
      final runner = PermissionBatchRunner(
        initial: initial,
        read: () async {
          events.add('read');
          return snapshot(states);
        },
        write: (code, mode) async {
          events.add('write:$code:$mode');
          states[code] = mode;
          return response(mode);
        },
        canContinue: () => true,
        onProgress: updates.add,
      );

      final result = await runner.run(const [
        BatchChoice(code: camera, mode: allow),
        BatchChoice(code: vibration, mode: ignore),
      ]);

      expect(events, [
        'read',
        'write:$camera:$allow',
        'read',
        'write:$vibration:$ignore',
        'read',
        'read',
      ]);
      expect(result.map((item) => item.outcome), [
        BatchOutcome.confirmed,
        BatchOutcome.confirmed,
      ]);
      expect(result.every((item) => item.submitted), isTrue);
      expect(result.map((item) => item.observedState), [allow, ignore]);
      expect(
        updates.any((items) => items.first.outcome == BatchOutcome.provisional),
        isTrue,
      );
      expect(() => updates.last.clear(), throwsUnsupportedError);
      expect(() => result.clear(), throwsUnsupportedError);
    },
  );

  test(
    'already selected state is not written and is finally verified',
    () async {
      final states = {camera: deny};
      var reads = 0;
      var writes = 0;
      final runner = PermissionBatchRunner(
        initial: snapshot(states),
        read: () async {
          reads++;
          return snapshot(states);
        },
        write: (code, mode) async {
          writes++;
          return response(mode);
        },
        canContinue: () => true,
        onProgress: (_) {},
      );
      final result = await runner.run(const [
        BatchChoice(code: camera, mode: deny),
      ]);
      expect(reads, 2);
      expect(writes, 0);
      expect(result.single.outcome, BatchOutcome.unchanged);
      expect(result.single.submitted, isFalse);
      expect(result.single.observedState, deny);
    },
  );

  for (final selection in [
    <BatchChoice>[],
    [
      const BatchChoice(code: camera, mode: allow),
      const BatchChoice(code: camera, mode: deny),
    ],
    [const BatchChoice(code: camera, mode: ignore)],
    [const BatchChoice(code: 999, mode: allow)],
  ]) {
    test('invalid selection $selection never reads or writes', () async {
      var reads = 0;
      var writes = 0;
      final runner = PermissionBatchRunner(
        initial: snapshot({camera: deny}),
        read: () async {
          reads++;
          return snapshot({camera: deny});
        },
        write: (code, mode) async {
          writes++;
          return response(mode);
        },
        canContinue: () => true,
        onProgress: (_) {},
      );
      await expectLater(runner.run(selection), throwsArgumentError);
      expect(reads, 0);
      expect(writes, 0);
    });
  }

  final staleCases = <String, (BatchSnapshot, BatchReason)>{
    'identity': (
      snapshot({camera: deny, microphone: deny}, token: 'new'),
      BatchReason.targetChanged,
    ),
    'service': (
      snapshot({camera: deny, microphone: deny}, serviceError: 'offline'),
      BatchReason.serviceUnavailable,
    ),
    'mapping': (
      snapshot({camera: deny, microphone: deny}, changedName: microphone),
      BatchReason.operationChanged,
    ),
    'allowed modes': (
      snapshot({camera: deny, microphone: deny}, disallowed: microphone),
      BatchReason.operationChanged,
    ),
    'state': (
      snapshot({camera: deny, microphone: allow}),
      BatchReason.stateChanged,
    ),
  };
  for (final entry in staleCases.entries) {
    test('stale ${entry.key} preflight skips the whole batch', () async {
      var writes = 0;
      final runner = PermissionBatchRunner(
        initial: snapshot({camera: deny, microphone: deny}),
        read: () async => entry.value.$1,
        write: (code, mode) async {
          writes++;
          return response(mode);
        },
        canContinue: () => true,
        onProgress: (_) {},
      );
      final result = await runner.run(choices);
      expect(writes, 0);
      expect(
        result.every((item) => item.outcome == BatchOutcome.skipped),
        isTrue,
      );
      expect(result.every((item) => item.reason == entry.value.$2), isTrue);
      expect(result.every((item) => !item.submitted), isTrue);
    });
  }

  test(
    'duplicate operation codes in a fresh snapshot prevent writes',
    () async {
      var writes = 0;
      final duplicate = BatchSnapshot(
        target: target(),
        serviceError: null,
        operations: [operation(camera, deny), operation(camera, deny)],
      );
      final runner = PermissionBatchRunner(
        initial: snapshot({camera: deny}),
        read: () async => duplicate,
        write: (code, mode) async {
          writes++;
          return response(mode);
        },
        canContinue: () => true,
        onProgress: (_) {},
      );
      final result = await runner.run(const [
        BatchChoice(code: camera, mode: allow),
      ]);
      expect(writes, 0);
      expect(result.single.outcome, BatchOutcome.skipped);
      expect(result.single.reason, BatchReason.operationChanged);
    },
  );

  for (final kind in [
    'exception',
    'bad requested',
    'bad matched',
    'mismatch',
  ]) {
    test('$kind after a submitted write prevents later writes', () async {
      final writes = <int>[];
      var reads = 0;
      final runner = PermissionBatchRunner(
        initial: snapshot({camera: deny, microphone: deny}),
        read: () async {
          reads++;
          return snapshot({camera: deny, microphone: deny});
        },
        write: (code, mode) async {
          writes.add(code);
          switch (kind) {
            case 'exception':
              throw StateError('operation_timeout: may still complete');
            case 'bad requested':
              return const BatchWriteResult(
                requestedState: deny,
                observedState: allow,
                matched: true,
              );
            case 'bad matched':
              return const BatchWriteResult(
                requestedState: allow,
                observedState: deny,
                matched: true,
              );
            default:
              return response(mode, observed: deny);
          }
        },
        canContinue: () => true,
        onProgress: (_) {},
      );
      final result = await runner.run(choices);
      expect(writes, [camera]);
      expect(result.first.submitted, isTrue);
      expect(
        result.first.outcome,
        kind == 'mismatch' ? BatchOutcome.mismatch : BatchOutcome.uncertain,
      );
      expect(result.last.outcome, BatchOutcome.skipped);
      expect(result.last.submitted, isFalse);
      expect(reads, kind == 'mismatch' ? 2 : 1);
      if (kind == 'exception') {
        expect(result.first.reason, BatchReason.writeFailed);
        expect(result.first.error, isA<StateError>());
      }
    });
  }

  test(
    'second write timing out preserves the first readback and skips the third',
    () async {
      final states = {camera: deny, microphone: deny, vibration: allow};
      final timeout = TimeoutException('operation_timeout: may still complete');
      final writes = <int>[];
      var reads = 0;
      final runner = PermissionBatchRunner(
        initial: snapshot(states),
        read: () async {
          reads++;
          return snapshot(states);
        },
        write: (code, mode) async {
          writes.add(code);
          if (code == microphone) throw timeout;
          states[code] = mode;
          return response(mode);
        },
        canContinue: () => true,
        onProgress: (_) {},
      );

      final result = await runner.run(const [
        BatchChoice(code: camera, mode: allow),
        BatchChoice(code: microphone, mode: allow),
        BatchChoice(code: vibration, mode: ignore),
      ]);

      expect(writes, [camera, microphone]);
      expect(reads, 2);
      expect(result[0].outcome, BatchOutcome.provisional);
      expect(result[0].reason, BatchReason.writeFailed);
      expect(result[0].observedState, allow);
      expect(result[0].submitted, isTrue);
      expect(result[1].outcome, BatchOutcome.uncertain);
      expect(result[1].reason, BatchReason.writeFailed);
      expect(identical(result[1].error, timeout), isTrue);
      expect(result[1].submitted, isTrue);
      expect(result[2].outcome, BatchOutcome.skipped);
      expect(result[2].submitted, isFalse);
    },
  );

  test('a mismatched write with a failed detail read is uncertain', () async {
    var reads = 0;
    final writes = <int>[];
    final runner = PermissionBatchRunner(
      initial: snapshot({camera: deny, microphone: deny}),
      read: () async {
        reads++;
        if (reads == 1) return snapshot({camera: deny, microphone: deny});
        throw StateError('detail read failed');
      },
      write: (code, mode) async {
        writes.add(code);
        return response(mode, observed: deny);
      },
      canContinue: () => true,
      onProgress: (_) {},
    );
    final result = await runner.run(choices);
    expect(writes, [camera]);
    expect(result.first.outcome, BatchOutcome.uncertain);
    expect(result.first.observedState, deny);
    expect(result.first.error, isA<StateError>());
    expect(result.last.outcome, BatchOutcome.skipped);
  });

  for (final change in [
    'identity',
    'mapping',
    'allowed',
    'state',
    'read error',
  ]) {
    test('post-write $change halts the remaining batch', () async {
      var reads = 0;
      final writes = <int>[];
      final runner = PermissionBatchRunner(
        initial: snapshot({camera: deny, microphone: deny}),
        read: () async {
          reads++;
          if (reads == 1) return snapshot({camera: deny, microphone: deny});
          if (change == 'read error') throw StateError('readback unavailable');
          return snapshot(
            {camera: change == 'state' ? deny : allow, microphone: deny},
            token: change == 'identity' ? 'replacement' : 'install',
            changedName: change == 'mapping' ? camera : null,
            disallowed: change == 'allowed' ? camera : null,
          );
        },
        write: (code, mode) async {
          writes.add(code);
          return response(mode);
        },
        canContinue: () => true,
        onProgress: (_) {},
      );
      final result = await runner.run(choices);
      expect(writes, [camera]);
      expect(
        result.first.outcome,
        change == 'state' ? BatchOutcome.mismatch : BatchOutcome.uncertain,
      );
      expect(result.last.outcome, BatchOutcome.skipped);
      expect(result.last.submitted, isFalse);
    });
  }

  test(
    'later operation changing an earlier one stops unsubmitted work',
    () async {
      final states = {camera: deny, microphone: deny, vibration: allow};
      final writes = <int>[];
      final runner = PermissionBatchRunner(
        initial: snapshot(states),
        read: () async => snapshot(states),
        write: (code, mode) async {
          writes.add(code);
          states[code] = mode;
          if (code == microphone) states[camera] = deny;
          return response(mode);
        },
        canContinue: () => true,
        onProgress: (_) {},
      );
      final result = await runner.run(const [
        BatchChoice(code: camera, mode: allow),
        BatchChoice(code: microphone, mode: allow),
        BatchChoice(code: vibration, mode: ignore),
      ]);
      expect(writes, [camera, microphone]);
      expect(result[0].outcome, BatchOutcome.mismatch);
      expect(result[0].observedState, deny);
      expect(result[1].outcome, BatchOutcome.provisional);
      expect(result[2].outcome, BatchOutcome.skipped);
    },
  );

  test(
    'a changed later operation is not submitted after the first readback',
    () async {
      final states = {camera: deny, microphone: deny};
      final writes = <int>[];
      final runner = PermissionBatchRunner(
        initial: snapshot(states),
        read: () async => snapshot(states),
        write: (code, mode) async {
          writes.add(code);
          states[code] = mode;
          states[microphone] = allow;
          return response(mode);
        },
        canContinue: () => true,
        onProgress: (_) {},
      );
      final result = await runner.run(choices);
      expect(writes, [camera]);
      expect(result.first.outcome, BatchOutcome.provisional);
      expect(result.last.outcome, BatchOutcome.skipped);
      expect(result.last.reason, BatchReason.stateChanged);
    },
  );

  test('failed final read leaves previous readbacks provisional', () async {
    final states = {camera: deny, microphone: deny};
    var reads = 0;
    final runner = PermissionBatchRunner(
      initial: snapshot(states),
      read: () async {
        reads++;
        if (reads == 4) throw StateError('final read unavailable');
        return snapshot(states);
      },
      write: (code, mode) async {
        states[code] = mode;
        return response(mode);
      },
      canContinue: () => true,
      onProgress: (_) {},
    );
    final result = await runner.run(choices);
    expect(reads, 4);
    expect(
      result.every((item) => item.outcome == BatchOutcome.provisional),
      isTrue,
    );
    expect(
      result.every((item) => item.reason == BatchReason.finalReadFailed),
      isTrue,
    );
    expect(result.every((item) => item.error is StateError), isTrue);
  });

  test('final snapshot reports earlier drift separately', () async {
    final states = {camera: deny, microphone: deny};
    var reads = 0;
    final runner = PermissionBatchRunner(
      initial: snapshot(states),
      read: () async {
        reads++;
        if (reads == 4) states[camera] = deny;
        return snapshot(states);
      },
      write: (code, mode) async {
        states[code] = mode;
        return response(mode);
      },
      canContinue: () => true,
      onProgress: (_) {},
    );
    final result = await runner.run(choices);
    expect(result[0].outcome, BatchOutcome.mismatch);
    expect(result[0].observedState, deny);
    expect(result[1].outcome, BatchOutcome.confirmed);
  });

  test(
    'changed identity at final snapshot leaves readbacks unconfirmed',
    () async {
      final states = {camera: deny, microphone: deny};
      var reads = 0;
      final runner = PermissionBatchRunner(
        initial: snapshot(states),
        read: () async {
          reads++;
          return snapshot(
            states,
            token: reads == 4 ? 'replacement' : 'install',
          );
        },
        write: (code, mode) async {
          states[code] = mode;
          return response(mode);
        },
        canContinue: () => true,
        onProgress: (_) {},
      );
      final result = await runner.run(choices);
      expect(
        result.every((item) => item.outcome == BatchOutcome.provisional),
        isTrue,
      );
      expect(
        result.every((item) => item.reason == BatchReason.targetChanged),
        isTrue,
      );
    },
  );

  test('service error preserves its message and prevents writes', () async {
    var writes = 0;
    final runner = PermissionBatchRunner(
      initial: snapshot({camera: deny}),
      read: () async =>
          snapshot({camera: deny}, serviceError: 'Thanox disconnected'),
      write: (code, mode) async {
        writes++;
        return response(mode);
      },
      canContinue: () => true,
      onProgress: (_) {},
    );
    final result = await runner.run(const [
      BatchChoice(code: camera, mode: allow),
    ]);
    expect(writes, 0);
    expect(result.single.outcome, BatchOutcome.skipped);
    expect(result.single.reason, BatchReason.serviceUnavailable);
    expect(result.single.error, 'Thanox disconnected');
  });

  test('interruption before preflight starts no reads or writes', () async {
    var reads = 0;
    var writes = 0;
    final runner = PermissionBatchRunner(
      initial: snapshot({camera: deny, microphone: deny}),
      read: () async {
        reads++;
        return snapshot({camera: deny, microphone: deny});
      },
      write: (code, mode) async {
        writes++;
        return response(mode);
      },
      canContinue: () => false,
      onProgress: (_) {},
    );
    final result = await runner.run(choices);
    expect(reads, 0);
    expect(writes, 0);
    expect(
      result.every((item) => item.outcome == BatchOutcome.skipped),
      isTrue,
    );
    expect(
      result.every((item) => item.reason == BatchReason.interrupted),
      isTrue,
    );
  });

  test('interruption during a pending preflight prevents writes', () async {
    final pending = Completer<BatchSnapshot>();
    var active = true;
    var writes = 0;
    final runner = PermissionBatchRunner(
      initial: snapshot({camera: deny, microphone: deny}),
      read: () => pending.future,
      write: (code, mode) async {
        writes++;
        return response(mode);
      },
      canContinue: () => active,
      onProgress: (_) {},
    );
    final future = runner.run(choices);
    active = false;
    pending.complete(snapshot({camera: deny, microphone: deny}));
    final result = await future;
    expect(writes, 0);
    expect(
      result.every((item) => item.outcome == BatchOutcome.skipped),
      isTrue,
    );
  });

  test('interruption during a submitted write preserves uncertainty', () async {
    final pending = Completer<BatchWriteResult>();
    var active = true;
    var reads = 0;
    final writes = <int>[];
    final runner = PermissionBatchRunner(
      initial: snapshot({camera: deny, microphone: deny}),
      read: () async {
        reads++;
        return snapshot({camera: deny, microphone: deny});
      },
      write: (code, mode) {
        writes.add(code);
        return pending.future;
      },
      canContinue: () => active,
      onProgress: (_) {},
    );
    final future = runner.run(choices);
    await Future<void>.delayed(Duration.zero);
    expect(writes, [camera]);
    active = false;
    pending.complete(response(allow));
    final result = await future;
    expect(reads, 1);
    expect(writes, [camera]);
    expect(result.first.outcome, BatchOutcome.uncertain);
    expect(result.first.reason, BatchReason.interrupted);
    expect(result.first.submitted, isTrue);
    expect(result.last.outcome, BatchOutcome.skipped);
    expect(result.last.submitted, isFalse);
  });

  test('interruption during post-write read submits no later write', () async {
    final pending = Completer<BatchSnapshot>();
    var active = true;
    var reads = 0;
    final writes = <int>[];
    final runner = PermissionBatchRunner(
      initial: snapshot({camera: deny, microphone: deny}),
      read: () {
        reads++;
        return reads == 1
            ? Future.value(snapshot({camera: deny, microphone: deny}))
            : pending.future;
      },
      write: (code, mode) async {
        writes.add(code);
        return response(mode);
      },
      canContinue: () => active,
      onProgress: (_) {},
    );
    final future = runner.run(choices);
    await Future<void>.delayed(Duration.zero);
    expect(writes, [camera]);
    expect(reads, 2);
    active = false;
    pending.complete(snapshot({camera: allow, microphone: deny}));
    final result = await future;
    expect(writes, [camera]);
    expect(reads, 2);
    expect(result.first.outcome, BatchOutcome.provisional);
    expect(result.first.reason, BatchReason.interrupted);
    expect(result.last.outcome, BatchOutcome.skipped);
  });

  test(
    'stop triggered by progress before callback leaves the write unsubmitted',
    () async {
      var active = true;
      var writes = 0;
      final runner = PermissionBatchRunner(
        initial: snapshot({camera: deny, microphone: deny}),
        read: () async => snapshot({camera: deny, microphone: deny}),
        write: (code, mode) async {
          writes++;
          return response(mode);
        },
        canContinue: () => active,
        onProgress: (items) {
          if (items.first.outcome == BatchOutcome.inFlight) active = false;
        },
      );
      final result = await runner.run(choices);
      expect(writes, 0);
      expect(
        result.every((item) => item.outcome == BatchOutcome.skipped),
        isTrue,
      );
      expect(result.every((item) => !item.submitted), isTrue);
    },
  );

  test('a second start is rejected while a batch is active', () async {
    final pending = Completer<BatchSnapshot>();
    var active = true;
    final blocked = PermissionBatchRunner(
      initial: snapshot({camera: deny}),
      read: () => pending.future,
      write: (code, mode) async => response(mode),
      canContinue: () => active,
      onProgress: (_) {},
    );
    final first = blocked.run(const [BatchChoice(code: camera, mode: allow)]);
    await expectLater(
      blocked.run(const [BatchChoice(code: camera, mode: allow)]),
      throwsStateError,
    );
    active = false;
    pending.complete(snapshot({camera: deny}));
    expect((await first).single.outcome, BatchOutcome.skipped);
  });

  test(
    'selection and allowed state lists are frozen before asynchronous reads',
    () async {
      final pending = Completer<BatchSnapshot>();
      final allowed = [allow, deny];
      final initial = BatchSnapshot(
        target: target(),
        serviceError: null,
        operations: [operation(camera, deny, allowedStates: allowed)],
      );
      final selection = [const BatchChoice(code: camera, mode: allow)];
      final states = {camera: deny};
      var reads = 0;
      final writes = <int>[];
      final runner = PermissionBatchRunner(
        initial: initial,
        read: () {
          reads++;
          return reads == 1 ? pending.future : Future.value(snapshot(states));
        },
        write: (code, mode) async {
          writes.add(code);
          states[code] = mode;
          return response(mode);
        },
        canContinue: () => true,
        onProgress: (_) {},
      );
      final future = runner.run(selection);
      selection.clear();
      allowed.clear();
      pending.complete(snapshot(states));
      final result = await future;
      expect(writes, [camera]);
      expect(result.single.outcome, BatchOutcome.confirmed);
    },
  );
}
