// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';
import '../../transport/mux_connection.dart';

/// Remote namespace `forgePanel`.
class ForgePanelApi {
  ForgePanelApi(this._rpc, this._mux);

  final UnaryRpc _rpc;

  final MuxConnection _mux;

  /// List the local branches that can start a worktree of the Session\
  Future<Object?> branches(Map<String, Object?> session) {
    return _rpc.call('forgePanel/branches', {'session': session});
  }

  /// Withdraw the open worktree request of a Session with its failed attempt, which lets a waiting message go on in the current checkout; without a request the Session is unchanged. Withdrawing needs no worktree service.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> cancelWorktree(Map<String, Object?> session) {
    return _rpc.call('forgePanel/cancelWorktree', {'session': session});
  }

  /// Load complete checks for the change request whose list the user opened.
  Future<Object?> changeRequestChecks(Map<String, Object?> session) {
    return _rpc.call('forgePanel/changeRequestChecks', {'session': session});
  }

  /// List the commits of a change request of a Session at its current head, which the changes view can show one or several of instead of the whole change request.
  Future<Object?> changeRequestCommits(Map<String, Object?> session) {
    return _rpc.call('forgePanel/changeRequestCommits', {'session': session});
  }

  /// Read the changes of a change request of a Session as its code host computes them, with each file\
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> changeRequestDiff(Map<String, Object?> session) {
    return _rpc.call('forgePanel/changeRequestDiff', {'session': session});
  }

  /// Read the review threads of a change request of a Session at the head commit of its displayed diff. Threads read at the same head commit and update time are reused from memory, for any Session, until they are `reviewRefreshMs` old, `maxCachedReviewBytes` evicts them, or a review write through this panel drops them; a read again after that age, or a `fresh` read, shows threads resolved elsewhere since, which do not change a GitHub pull request\
  Future<Object?> changeRequestReview(Map<String, Object?> session) {
    return _rpc.call('forgePanel/changeRequestReview', {'session': session});
  }

  /// Write to the review threads or the pending review of a change request of a Session while its head is still the head the user saw. The threads kept for the change request are dropped once the host answers, so the next read shows the write, which a resolve does not show through a GitHub pull request\
  Future<Object?> changeRequestReviewWrite(Map<String, Object?> session) {
    return _rpc.call('forgePanel/changeRequestReviewWrite', {'session': session});
  }

  /// Stream the last known state of every change request that a listed Session the caller may read binds: the stored states first, then each state a poll changes or a new binding reveals. Listing reads no Session log: loaded Sessions report their bindings, others the cached Session summary, and a Session without one shows nothing until it is opened. Closed requests are polled at the idle cadence so reopening is observed. The stream ends when `signal` aborts or the Remote stops.
  Stream<Object?> changeRequestStates() {
    final stream = _mux.open('forgePanel/changeRequestStates', const <String, Object?>{});
    return stream.items;
  }

  /// Read one file of a change request\
  Future<Object?> changeRequestText(Map<String, Object?> session) {
    return _rpc.call('forgePanel/changeRequestText', {'session': session});
  }

  /// Read the signed-in user\
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> changeRequestViewed(Map<String, Object?> session) {
    return _rpc.call('forgePanel/changeRequestViewed', {'session': session});
  }

  /// Move a Session from its created worktree to the source checkout the worktree came from; the Session no longer works in the worktree. Runs as Agent maintenance, inside the wait of a message that waits for the removed worktree, which then goes on.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> continueInProject(Map<String, Object?> session) {
    return _rpc.call('forgePanel/continueInProject', {'session': session});
  }

  /// List the branches the `branch` scope of the Session\
  Future<Object?> diffBases(Map<String, Object?> session) {
    return _rpc.call('forgePanel/diffBases', {'session': session});
  }

  /// Hide a visible binding of a Session; other URLs leave the Session unchanged.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> dismiss(Map<String, Object?> session) {
    return _rpc.call('forgePanel/dismiss', {'session': session});
  }

  /// Stream the panel state of a Session: the current state first, then each later state. Intermediate states may be skipped when the reader is slower than the updates. The stream ends when `signal` aborts or the Remote stops.
  ///
  /// Weakly typed: typert tool schema: selected union branches overlap or have no required discriminator
  Stream<Object?> follow(Map<String, Object?> session) {
    final stream = _mux.open('forgePanel/follow', {'session': session});
    return stream.items;
  }

  /// List the commits of the `branch` scope of the Session\
  Future<Object?> localCommits(Map<String, Object?> session) {
    return _rpc.call('forgePanel/localCommits', {'session': session});
  }

  /// Read the changes one scope covers in the checkout of the Session\
  Future<Object?> localDiff(Map<String, Object?> session) {
    return _rpc.call('forgePanel/localDiff', {'session': session});
  }

  /// Read the new side of one changed file in a scope, which supplies the unchanged lines between its hunks: the index for `staged`, the last chosen commit for chosen commits of the `branch` scope, else the working tree.
  Future<Object?> localText(Map<String, Object?> session) {
    return _rpc.call('forgePanel/localText', {'session': session});
  }

  /// Mark a draft change request of a Session ready for review; the change request is polled again once the host answers.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> markReady(Map<String, Object?> session) {
    return _rpc.call('forgePanel/markReady', {'session': session});
  }

  /// Merge a change request of a Session while its head is still `headSha`; the change request is polled again once the host answers.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> merge(Map<String, Object?> session) {
    return _rpc.call('forgePanel/merge', {'session': session});
  }

  /// Reinspect a followed Session\
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> refresh(Map<String, Object?> session) {
    return _rpc.call('forgePanel/refresh', {'session': session});
  }

  /// Request reviews of a change request of a Session from more reviewers; the change request is polled again once the host answers.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> requestReviews(Map<String, Object?> session) {
    return _rpc.call('forgePanel/requestReviews', {'session': session});
  }

  /// Ask for a new worktree before the Session\
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> requestWorktree(Map<String, Object?> session) {
    return _rpc.call('forgePanel/requestWorktree', {'session': session});
  }

  /// Rerun the failed checks of a change request of a Session while its head is still the commit whose checks the user saw; the change request is polled again once the host answers.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> rerunChecks(Map<String, Object?> session) {
    return _rpc.call('forgePanel/rerunChecks', {'session': session});
  }

  /// Check out the created worktree of a Session again at its recorded directory when that directory is gone: its branch when the branch still exists, otherwise a new branch of the same name at the base commit. Changes that were never committed are not recovered. Runs as Agent maintenance, inside the wait of a message that waits for the restoration, which then goes on; without a missing directory the Session is unchanged.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> restoreWorktree(Map<String, Object?> session) {
    return _rpc.call('forgePanel/restoreWorktree', {'session': session});
  }

  /// Make another attempt, with a new branch name, at the worktree a message of the Session waits for after a failed or stopped attempt.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> retryWorktree(Map<String, Object?> session) {
    return _rpc.call('forgePanel/retryWorktree', {'session': session});
  }

  /// List accounts a review of a change request of a Session can be requested from.
  Future<Object?> reviewerCandidates(Map<String, Object?> session) {
    return _rpc.call('forgePanel/reviewerCandidates', {'session': session});
  }

  /// Set or clear the signed-in user\
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> setFileViewed(Map<String, Object?> session) {
    return _rpc.call('forgePanel/setFileViewed', {'session': session});
  }

  /// Stop the creation a message of the Session waits for; the message keeps waiting with the request still open. Without such a creation the Session is unchanged.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> stopCreation(Map<String, Object?> session) {
    return _rpc.call('forgePanel/stopCreation', {'session': session});
  }

  /// Publish a line comment or completed review for a visible Session binding. The threads kept for the change request are dropped once the host answers, so the next read shows the comments.
  Future<Object?> submitReview(Map<String, Object?> session) {
    return _rpc.call('forgePanel/submitReview', {'session': session});
  }

  /// Bind a change request to a Session by URL, or restore a dismissed binding.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> track(Map<String, Object?> session) {
    return _rpc.call('forgePanel/track', {'session': session});
  }

  /// Bring the base branch\
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> updateBranch(Map<String, Object?> session) {
    return _rpc.call('forgePanel/updateBranch', {'session': session});
  }

  /// Read or await the worktree service\
  Stream<Object?> worktreeCleanup(Map<String, Object?> session) {
    final stream = _mux.open('forgePanel/worktreeCleanup', {'session': session});
    return stream.items;
  }

}
