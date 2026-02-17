;; title: ScholarChain
;; version: 1.0.0
;; summary: Research publication governance with multi-reviewer consensus and delegation support
;; description:
;;   ScholarChain enables decentralised governance of academic paper selection.
;;   Authors submit papers on-chain. A configurable set of reviewers cast accept/reject
;;   votes (or delegate their voting power to a trusted peer). A paper is accepted once
;;   it reaches the required quorum of "accept" votes, and rejected once the reject
;;   quorum is met. The contract owner administers reviewer membership and quorum settings.

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-OWNER             (err u100))
(define-constant ERR-NOT-REVIEWER          (err u101))
(define-constant ERR-ALREADY-REVIEWER      (err u102))
(define-constant ERR-PAPER-NOT-FOUND       (err u103))
(define-constant ERR-ALREADY-VOTED         (err u104))
(define-constant ERR-PAPER-CLOSED          (err u105))
(define-constant ERR-INVALID-QUORUM        (err u106))
(define-constant ERR-SELF-DELEGATE         (err u107))
(define-constant ERR-DELEGATE-NOT-REVIEWER (err u108))
(define-constant ERR-NO-DELEGATION         (err u109))
(define-constant ERR-INVALID-TITLE         (err u110))
(define-constant ERR-INVALID-HASH          (err u111))

;; Paper status values
(define-constant STATUS-OPEN     u0)
(define-constant STATUS-ACCEPTED u1)
(define-constant STATUS-REJECTED u2)

;; ============================================================
;; Data Variables
;; ============================================================

;; Running counter for paper IDs
(define-data-var next-paper-id uint u1)

;; Quorum: number of "accept" votes needed to accept a paper
(define-data-var accept-quorum uint u3)

;; Quorum: number of "reject" votes needed to reject a paper
(define-data-var reject-quorum uint u3)

;; Total number of active reviewers
(define-data-var reviewer-count uint u0)

;; ============================================================
;; Data Maps
;; ============================================================

;; Reviewer registry  { reviewer-address -> is-active }
(define-map reviewers
    principal
    bool)

;; Delegation map  { delegator -> delegate }
;; A reviewer may delegate their vote to another active reviewer.
(define-map delegations
    principal   ;; delegator
    principal)  ;; delegate

;; Paper storage
(define-map papers
    uint    ;; paper-id
    {
        author:       principal,
        title:        (string-ascii 128),
        content-hash: (buff 32),    ;; SHA-256 hash of off-chain content
        status:       uint,
        accept-votes: uint,
        reject-votes: uint,
        submitted-at: uint          ;; block height
    })

;; Vote record - tracks which *effective* reviewer principal cast a vote
;; (resolves delegation so a delegate cannot double-count)
(define-map votes
    { paper-id: uint, voter: principal }
    bool)   ;; true = accept, false = reject

;; ============================================================
;; Private Helpers
;; ============================================================

;; Resolve the effective voter: if `reviewer` has delegated, return the delegate,
;; otherwise return the reviewer themselves.
(define-private (resolve-voter (reviewer principal))
    (match (map-get? delegations reviewer)
        delegate delegate
        reviewer))

;; Check that a paper exists and is still open; return the paper tuple or an error.
(define-private (get-open-paper (paper-id uint))
    (match (map-get? papers paper-id)
        paper (if (is-eq (get status paper) STATUS-OPEN)
                  (ok paper)
                  ERR-PAPER-CLOSED)
        ERR-PAPER-NOT-FOUND))

;; ============================================================
;; Owner Administration
;; ============================================================

;; Add a new reviewer
(define-public (add-reviewer (reviewer principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
        (asserts! (is-none (map-get? reviewers reviewer)) ERR-ALREADY-REVIEWER)
        (map-set reviewers reviewer true)
        (var-set reviewer-count (+ (var-get reviewer-count) u1))
        (ok true)))

;; Remove an existing reviewer
(define-public (remove-reviewer (reviewer principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
        (asserts! (is-some (map-get? reviewers reviewer)) ERR-NOT-REVIEWER)
        (map-delete reviewers reviewer)
        ;; Clean up any delegation this reviewer had
        (map-delete delegations reviewer)
        (var-set reviewer-count (- (var-get reviewer-count) u1))
        (ok true)))

;; Update the accept quorum (minimum 1)
(define-public (set-accept-quorum (new-quorum uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
        (asserts! (>= new-quorum u1) ERR-INVALID-QUORUM)
        (var-set accept-quorum new-quorum)
        (ok true)))

;; Update the reject quorum (minimum 1)
(define-public (set-reject-quorum (new-quorum uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
        (asserts! (>= new-quorum u1) ERR-INVALID-QUORUM)
        (var-set reject-quorum new-quorum)
        (ok true)))

;; ============================================================
;; Paper Submission (open to any principal)
;; ============================================================

(define-public (submit-paper
                    (title        (string-ascii 128))
                    (content-hash (buff 32)))
    (let ((paper-id (var-get next-paper-id)))
        (asserts! (> (len title) u0) ERR-INVALID-TITLE)
        (asserts! (is-eq (len content-hash) u32) ERR-INVALID-HASH)
        (map-set papers paper-id
            {
                author:       tx-sender,
                title:        title,
                content-hash: content-hash,
                status:       STATUS-OPEN,
                accept-votes: u0,
                reject-votes: u0,
                submitted-at: stacks-block-height
            })
        (var-set next-paper-id (+ paper-id u1))
        (ok paper-id)))

;; ============================================================
;; Delegation
;; ============================================================

;; A reviewer delegates their voting power to another active reviewer.
;; Calling again overwrites the previous delegation.
(define-public (delegate-vote (delegate principal))
    (begin
        (asserts! (is-some (map-get? reviewers tx-sender)) ERR-NOT-REVIEWER)
        (asserts! (not (is-eq tx-sender delegate))         ERR-SELF-DELEGATE)
        (asserts! (is-some (map-get? reviewers delegate))  ERR-DELEGATE-NOT-REVIEWER)
        (map-set delegations tx-sender delegate)
        (ok true)))

;; Remove an existing delegation (revert to voting directly)
(define-public (revoke-delegation)
    (begin
        (asserts! (is-some (map-get? reviewers tx-sender)) ERR-NOT-REVIEWER)
        (asserts! (is-some (map-get? delegations tx-sender)) ERR-NO-DELEGATION)
        (map-delete delegations tx-sender)
        (ok true)))

;; ============================================================
;; Voting
;; ============================================================

;; Cast a vote on an open paper.
;;   `accept` = true  -> vote to accept
;;   `accept` = false -> vote to reject
;;
;; Delegation is resolved: if the caller has delegated, the vote is recorded
;; under the *delegate* principal so the delegate cannot also vote separately.
;; The caller must still be an active reviewer to initiate the transaction.
(define-public (cast-vote (paper-id uint) (accept bool))
    (let (
            (paper        (try! (get-open-paper paper-id)))
            (effective-voter (resolve-voter tx-sender))
        )
        ;; tx-sender must be a registered reviewer
        (asserts! (is-some (map-get? reviewers tx-sender)) ERR-NOT-REVIEWER)
        ;; The effective voter slot must not already be used
        (asserts! (is-none (map-get? votes { paper-id: paper-id, voter: effective-voter }))
                  ERR-ALREADY-VOTED)

        ;; Record the vote
        (map-set votes { paper-id: paper-id, voter: effective-voter } accept)

        ;; Update vote tallies and potentially finalise the paper
        (let (
                (new-accepts (if accept
                                 (+ (get accept-votes paper) u1)
                                 (get accept-votes paper)))
                (new-rejects (if accept
                                 (get reject-votes paper)
                                 (+ (get reject-votes paper) u1)))
                (new-status  (if (>= new-accepts (var-get accept-quorum))
                                 STATUS-ACCEPTED
                                 (if (>= new-rejects (var-get reject-quorum))
                                     STATUS-REJECTED
                                     STATUS-OPEN)))
            )
            (map-set papers paper-id
                (merge paper
                    {
                        accept-votes: new-accepts,
                        reject-votes: new-rejects,
                        status:       new-status
                    }))
            (ok new-status))))

;; ============================================================
;; Read-Only Functions
;; ============================================================

;; Retrieve full paper details
(define-read-only (get-paper (paper-id uint))
    (map-get? papers paper-id))

;; Check whether a principal is a registered reviewer
(define-read-only (is-reviewer (addr principal))
    (default-to false (map-get? reviewers addr)))

;; Check the current delegation for a reviewer (none if not delegated)
(define-read-only (get-delegation (delegator principal))
    (map-get? delegations delegator))

;; Check how a specific effective voter voted on a paper (none if not voted)
(define-read-only (get-vote (paper-id uint) (voter principal))
    (map-get? votes { paper-id: paper-id, voter: voter }))

;; Governance configuration snapshot
(define-read-only (get-governance-config)
    {
        accept-quorum:  (var-get accept-quorum),
        reject-quorum:  (var-get reject-quorum),
        reviewer-count: (var-get reviewer-count)
    })

;; Next paper ID (useful for iterating off-chain)
(define-read-only (get-next-paper-id)
    (var-get next-paper-id))
