/// The selected package identity as reported by Android.
class BatchTarget {
  const BatchTarget({
    required this.packageName,
    required this.userId,
    required this.uid,
    required this.identityToken,
  });

  final String packageName;
  final int userId;
  final int uid;
  final String? identityToken;
}

/// One operation and the states verified for the selected package.
class BatchOperation {
  BatchOperation({
    required this.code,
    required this.name,
    required this.permission,
    required this.runtime,
    required this.state,
    required List<String> allowedStates,
  }) : allowedStates = List.unmodifiable(allowedStates);

  final int code;
  final String name;
  final String? permission;
  final bool runtime;
  final String state;
  final List<String> allowedStates;
}

/// A complete details response; it is not a guarantee of future state.
class BatchSnapshot {
  BatchSnapshot({
    required this.target,
    required this.serviceError,
    required List<BatchOperation> operations,
  }) : operations = List.unmodifiable(operations);

  final BatchTarget target;
  final String? serviceError;
  final List<BatchOperation> operations;
}

class BatchChoice {
  const BatchChoice({required this.code, required this.mode});

  final int code;
  final String mode;
}

class BatchWriteResult {
  const BatchWriteResult({
    required this.requestedState,
    required this.observedState,
    required this.matched,
  });

  final String requestedState;
  final String observedState;
  final bool matched;
}

enum BatchOutcome {
  pending,
  inFlight,
  provisional,
  confirmed,
  unchanged,
  mismatch,
  uncertain,
  skipped,
}

enum BatchReason {
  interrupted,
  targetChanged,
  serviceUnavailable,
  operationChanged,
  stateChanged,
  readFailed,
  writeFailed,
  invalidResponse,
  finalReadFailed,
}

/// `submitted` means the write callback was invoked, not that it completed.
class BatchItemResult {
  const BatchItemResult({
    required this.code,
    required this.mode,
    required this.outcome,
    required this.submitted,
    this.observedState,
    this.reason,
    this.error,
  });

  final int code;
  final String mode;
  final BatchOutcome outcome;
  final bool submitted;
  final String? observedState;
  final BatchReason? reason;
  final Object? error;
}

/// Executes a batch through caller-supplied single-operation callbacks.
///
/// `canContinue` must remain false once the UI observes an interruption.
/// A submitted callback may still start or finish after that interruption.
class PermissionBatchRunner {
  PermissionBatchRunner({
    required BatchSnapshot initial,
    required this.read,
    required this.write,
    required this.canContinue,
    required this.onProgress,
  }) : initial = _copySnapshot(initial);

  final BatchSnapshot initial;
  final Future<BatchSnapshot> Function() read;
  final Future<BatchWriteResult> Function(int code, String mode) write;
  final bool Function() canContinue;
  final void Function(List<BatchItemResult>) onProgress;

  bool _running = false;
  bool _interrupted = false;

  Future<List<BatchItemResult>> run(List<BatchChoice> choices) async {
    if (_running) throw StateError('A batch is already running');
    _running = true;
    _interrupted = false;
    try {
      return await _run(choices);
    } finally {
      _running = false;
    }
  }

  Future<List<BatchItemResult>> _run(List<BatchChoice> selections) async {
    final choices = List<BatchChoice>.unmodifiable(
      selections.map((item) => BatchChoice(code: item.code, mode: item.mode)),
    );
    final candidateOps = _operations(initial);
    _validateSelections(initial, candidateOps, choices);
    final initialOps = candidateOps!;

    final results = <BatchItemResult>[
      for (final choice in choices)
        BatchItemResult(
          code: choice.code,
          mode: choice.mode,
          outcome: BatchOutcome.pending,
          submitted: false,
        ),
    ];

    void publish() => onProgress(List.unmodifiable(results));

    void update(
      int index,
      BatchOutcome outcome, {
      bool? submitted,
      String? observedState,
      BatchReason? reason,
      Object? error,
    }) {
      final previous = results[index];
      results[index] = BatchItemResult(
        code: previous.code,
        mode: previous.mode,
        outcome: outcome,
        submitted: submitted ?? previous.submitted,
        observedState: observedState ?? previous.observedState,
        reason: reason,
        error: error,
      );
    }

    void skipPending(BatchReason reason, [Object? error]) {
      for (var index = 0; index < results.length; index++) {
        if (results[index].outcome == BatchOutcome.pending) {
          update(index, BatchOutcome.skipped, reason: reason, error: error);
        }
      }
      publish();
    }

    void leaveProvisional(BatchReason reason, [Object? error]) {
      for (var index = 0; index < results.length; index++) {
        if (results[index].outcome == BatchOutcome.provisional) {
          update(index, BatchOutcome.provisional, reason: reason, error: error);
        }
      }
      publish();
    }

    List<BatchItemResult> done() => List.unmodifiable(results);

    publish();
    if (!_mayContinue()) {
      skipPending(BatchReason.interrupted);
      return done();
    }

    BatchSnapshot current;
    try {
      current = _copySnapshot(await read());
    } catch (error) {
      skipPending(BatchReason.readFailed, error);
      return done();
    }
    if (!_mayContinue()) {
      skipPending(BatchReason.interrupted);
      return done();
    }
    final initialProblem = _checkPreflight(
      initial,
      initialOps,
      choices,
      current,
    );
    if (initialProblem != null) {
      skipPending(initialProblem, current.serviceError);
      return done();
    }

    for (var index = 0; index < choices.length; index++) {
      if (!_mayContinue()) {
        skipPending(BatchReason.interrupted);
        leaveProvisional(BatchReason.interrupted);
        return done();
      }
      final choice = choices[index];
      final oldOperation = initialOps[choice.code]!;
      final problem = _checkChoice(initial, oldOperation, choice, current);
      if (problem != null) {
        skipPending(problem, current.serviceError);
        leaveProvisional(problem, current.serviceError);
        return done();
      }

      if (oldOperation.state == choice.mode) {
        update(
          index,
          BatchOutcome.provisional,
          observedState: oldOperation.state,
        );
        publish();
        continue;
      }

      update(index, BatchOutcome.inFlight, submitted: true);
      publish();
      if (!_mayContinue()) {
        // No callback was invoked, so this item is still known to be unsubmitted.
        update(
          index,
          BatchOutcome.skipped,
          submitted: false,
          reason: BatchReason.interrupted,
        );
        skipPending(BatchReason.interrupted);
        leaveProvisional(BatchReason.interrupted);
        return done();
      }
      BatchWriteResult response;
      try {
        response = await write(choice.code, choice.mode);
      } catch (error) {
        update(
          index,
          BatchOutcome.uncertain,
          reason: BatchReason.writeFailed,
          error: error,
        );
        skipPending(BatchReason.writeFailed);
        leaveProvisional(BatchReason.writeFailed);
        return done();
      }
      if (response.requestedState != choice.mode ||
          response.matched != (response.observedState == choice.mode)) {
        update(
          index,
          BatchOutcome.uncertain,
          observedState: response.observedState,
          reason: BatchReason.invalidResponse,
        );
        skipPending(BatchReason.invalidResponse);
        leaveProvisional(BatchReason.invalidResponse);
        return done();
      }
      if (!_mayContinue()) {
        update(
          index,
          response.matched ? BatchOutcome.uncertain : BatchOutcome.mismatch,
          observedState: response.observedState,
          reason: BatchReason.interrupted,
        );
        skipPending(BatchReason.interrupted);
        leaveProvisional(BatchReason.interrupted);
        return done();
      }

      try {
        current = _copySnapshot(await read());
      } catch (error) {
        update(
          index,
          BatchOutcome.uncertain,
          observedState: response.observedState,
          reason: BatchReason.readFailed,
          error: error,
        );
        skipPending(BatchReason.readFailed);
        leaveProvisional(BatchReason.readFailed);
        return done();
      }
      final baseProblem = _checkTarget(initial, current);
      if (baseProblem != null) {
        update(
          index,
          BatchOutcome.uncertain,
          observedState: response.observedState,
          reason: baseProblem,
          error: current.serviceError,
        );
        skipPending(baseProblem, current.serviceError);
        leaveProvisional(baseProblem, current.serviceError);
        return done();
      }
      final operations = _operations(current);
      final observed = operations?[choice.code];
      if (!_sameOperation(oldOperation, observed) ||
          !(observed?.allowedStates.contains(choice.mode) ?? false)) {
        update(
          index,
          BatchOutcome.uncertain,
          observedState: response.observedState,
          reason: BatchReason.operationChanged,
        );
        skipPending(BatchReason.operationChanged);
        leaveProvisional(BatchReason.operationChanged);
        return done();
      }
      if (observed!.state != response.observedState) {
        update(
          index,
          BatchOutcome.mismatch,
          observedState: observed.state,
          reason: BatchReason.stateChanged,
        );
        skipPending(BatchReason.stateChanged);
        leaveProvisional(BatchReason.stateChanged);
        return done();
      }
      update(
        index,
        response.matched ? BatchOutcome.provisional : BatchOutcome.mismatch,
        observedState: observed.state,
        reason: response.matched ? null : BatchReason.stateChanged,
      );
      var earlierChanged = false;
      for (var previous = 0; previous < index; previous++) {
        if (results[previous].outcome != BatchOutcome.provisional) continue;
        final earlier = operations?[choices[previous].code];
        if (!_sameOperation(initialOps[choices[previous].code]!, earlier) ||
            !(earlier?.allowedStates.contains(choices[previous].mode) ??
                false)) {
          update(
            previous,
            BatchOutcome.uncertain,
            reason: BatchReason.operationChanged,
          );
          earlierChanged = true;
        } else if (earlier!.state != choices[previous].mode) {
          update(
            previous,
            BatchOutcome.mismatch,
            observedState: earlier.state,
            reason: BatchReason.stateChanged,
          );
          earlierChanged = true;
        }
      }
      publish();
      if (earlierChanged || !response.matched) {
        skipPending(BatchReason.stateChanged);
        leaveProvisional(BatchReason.stateChanged);
        return done();
      }
    }

    if (!_mayContinue()) {
      leaveProvisional(BatchReason.interrupted);
      return done();
    }
    BatchSnapshot finalSnapshot;
    try {
      finalSnapshot = _copySnapshot(await read());
    } catch (error) {
      leaveProvisional(BatchReason.finalReadFailed, error);
      return done();
    }
    final finalProblem = _checkTarget(initial, finalSnapshot);
    if (finalProblem != null) {
      leaveProvisional(finalProblem, finalSnapshot.serviceError);
      return done();
    }
    final finalOps = _operations(finalSnapshot);
    for (var index = 0; index < choices.length; index++) {
      final choice = choices[index];
      final observed = finalOps?[choice.code];
      if (!_sameOperation(initialOps[choice.code]!, observed) ||
          !(observed?.allowedStates.contains(choice.mode) ?? false)) {
        update(
          index,
          BatchOutcome.uncertain,
          reason: BatchReason.operationChanged,
        );
      } else if (observed!.state != choice.mode) {
        update(
          index,
          BatchOutcome.mismatch,
          observedState: observed.state,
          reason: BatchReason.stateChanged,
        );
      } else {
        update(
          index,
          results[index].submitted
              ? BatchOutcome.confirmed
              : BatchOutcome.unchanged,
          observedState: observed.state,
        );
      }
    }
    publish();
    return done();
  }

  bool _mayContinue() {
    if (_interrupted) return false;
    try {
      if (!canContinue()) _interrupted = true;
    } catch (_) {
      _interrupted = true;
    }
    return !_interrupted;
  }
}

BatchSnapshot _copySnapshot(BatchSnapshot snapshot) => BatchSnapshot(
  target: BatchTarget(
    packageName: snapshot.target.packageName,
    userId: snapshot.target.userId,
    uid: snapshot.target.uid,
    identityToken: snapshot.target.identityToken,
  ),
  serviceError: snapshot.serviceError,
  operations: [
    for (final operation in snapshot.operations)
      BatchOperation(
        code: operation.code,
        name: operation.name,
        permission: operation.permission,
        runtime: operation.runtime,
        state: operation.state,
        allowedStates: operation.allowedStates,
      ),
  ],
);

Map<int, BatchOperation>? _operations(BatchSnapshot snapshot) {
  final result = <int, BatchOperation>{};
  for (final operation in snapshot.operations) {
    if (operation.code < 0 || result.containsKey(operation.code)) return null;
    result[operation.code] = operation;
  }
  return result;
}

void _validateSelections(
  BatchSnapshot initial,
  Map<int, BatchOperation>? operations,
  List<BatchChoice> choices,
) {
  final target = initial.target;
  if (target.packageName.trim().isEmpty ||
      target.userId < 0 ||
      target.uid < 0 ||
      target.uid ~/ 100000 != target.userId ||
      target.identityToken == null ||
      target.identityToken!.trim().isEmpty ||
      initial.serviceError != null ||
      operations == null ||
      choices.isEmpty) {
    throw ArgumentError('Invalid initial batch target or selections');
  }
  final seen = <int>{};
  for (final choice in choices) {
    final operation = operations[choice.code];
    if (!seen.add(choice.code) ||
        choice.mode.trim().isEmpty ||
        operation == null ||
        operation.name.trim().isEmpty ||
        operation.state.trim().isEmpty ||
        !operation.allowedStates.contains(choice.mode)) {
      throw ArgumentError('Invalid or unsupported batch selection');
    }
  }
}

BatchReason? _checkTarget(BatchSnapshot initial, BatchSnapshot actual) {
  final original = initial.target;
  final current = actual.target;
  if (original.packageName != current.packageName ||
      original.userId != current.userId ||
      original.uid != current.uid ||
      original.identityToken != current.identityToken ||
      current.identityToken == null ||
      current.identityToken!.trim().isEmpty) {
    return BatchReason.targetChanged;
  }
  if (actual.serviceError != null) return BatchReason.serviceUnavailable;
  return null;
}

bool _sameOperation(BatchOperation original, BatchOperation? actual) =>
    actual != null &&
    original.code == actual.code &&
    original.name == actual.name &&
    original.permission == actual.permission &&
    original.runtime == actual.runtime;

BatchReason? _checkChoice(
  BatchSnapshot initial,
  BatchOperation original,
  BatchChoice choice,
  BatchSnapshot actual,
) {
  final targetProblem = _checkTarget(initial, actual);
  if (targetProblem != null) return targetProblem;
  final operation = _operations(actual)?[choice.code];
  if (!_sameOperation(original, operation) ||
      !(operation?.allowedStates.contains(choice.mode) ?? false)) {
    return BatchReason.operationChanged;
  }
  return operation!.state == original.state ? null : BatchReason.stateChanged;
}

BatchReason? _checkPreflight(
  BatchSnapshot initial,
  Map<int, BatchOperation> originalOperations,
  List<BatchChoice> choices,
  BatchSnapshot actual,
) {
  for (final choice in choices) {
    final problem = _checkChoice(
      initial,
      originalOperations[choice.code]!,
      choice,
      actual,
    );
    if (problem != null) return problem;
  }
  return null;
}
