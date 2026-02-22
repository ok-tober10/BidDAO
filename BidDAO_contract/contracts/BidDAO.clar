;; title: BidDAO
;; version: 1.0.0
;; summary: Supplier Evaluation Protocol with Transparent Bidding, Reputation Scoring, and Multi-sig Contract Awards
;; description:
;;   A decentralized procurement DAO where buyers post procurement requests, suppliers submit bids
;;   with on-chain proposal hashes, authorized DAO signers evaluate and propose contract awards,
;;   and a configurable multi-signature threshold must be reached before an award is executed.
;;   Supplier reputation scores are maintained on-chain and updated by signers post-completion.

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-OWNER             (err u100))
(define-constant ERR-NOT-AUTHORIZED        (err u101))
(define-constant ERR-REQUEST-NOT-FOUND     (err u102))
(define-constant ERR-REQUEST-CLOSED        (err u103))
(define-constant ERR-BID-NOT-FOUND         (err u104))
(define-constant ERR-BID-ALREADY-EXISTS    (err u105))
(define-constant ERR-INVALID-AMOUNT        (err u106))
(define-constant ERR-AWARD-NOT-FOUND       (err u107))
(define-constant ERR-ALREADY-APPROVED      (err u108))
(define-constant ERR-INSUFFICIENT-APPROVALS (err u109))
(define-constant ERR-AWARD-ALREADY-EXECUTED (err u110))
(define-constant ERR-SIGNER-ALREADY-EXISTS (err u111))
(define-constant ERR-SIGNER-NOT-FOUND      (err u112))
(define-constant ERR-SUPPLIER-NOT-FOUND    (err u113))
(define-constant ERR-BID-NOT-ACTIVE        (err u114))
(define-constant ERR-DEADLINE-PASSED       (err u115))
(define-constant ERR-AWARD-ALREADY-EXISTS  (err u116))
(define-constant ERR-INVALID-SCORE-DELTA   (err u117))
(define-constant ERR-INVALID-THRESHOLD     (err u118))

;; Procurement request status codes
(define-constant STATUS-OPEN       u1)
(define-constant STATUS-EVALUATING u2)
(define-constant STATUS-AWARDED    u3)
(define-constant STATUS-CLOSED     u4)

;; Bid status codes
(define-constant BID-ACTIVE       u1)
(define-constant BID-UNDER-REVIEW u2)
(define-constant BID-ACCEPTED     u3)
(define-constant BID-REJECTED     u4)
(define-constant BID-WITHDRAWN    u5)

;; Award status codes
(define-constant AWARD-PENDING  u1)
(define-constant AWARD-EXECUTED u2)

;; Reputation bounds
(define-constant MAX-SCORE          u100)
(define-constant INITIAL-REPUTATION u50)

;; ============================================================
;; Data Variables
;; ============================================================

(define-data-var request-counter   uint u0)
(define-data-var award-counter     uint u0)
(define-data-var signer-count      uint u0)
;; Minimum number of signer approvals needed to execute an award
(define-data-var required-approvals uint u2)

;; ============================================================
;; Data Maps
;; ============================================================

;; Authorized multi-sig DAO signers
(define-map authorized-signers
  principal
  { active: bool, added-at: uint }
)

;; Procurement requests posted by buyers
(define-map procurement-requests
  uint   ;; request-id
  {
    title:       (string-ascii 100),
    description: (string-ascii 500),
    budget:      uint,             ;; maximum acceptable bid (in micro-STX or tokens)
    requester:   principal,
    status:      uint,
    deadline:    uint,             ;; block height after which no new bids are accepted
    bid-count:   uint,
    created-at:  uint              ;; block height
  }
)

;; Bids keyed by (request-id, supplier)
(define-map bids
  { request-id: uint, supplier: principal }
  {
    amount:        uint,
    proposal-hash: (buff 32),      ;; SHA-256 hash of the off-chain proposal document
    status:        uint,
    submitted-at:  uint,           ;; block height
    reviewed-by:   (optional principal)
  }
)

;; Supplier reputation registry
(define-map supplier-reputation
  principal
  {
    score:               uint,     ;; 0-100
    total-bids:          uint,
    awarded-contracts:   uint,
    completed-contracts: uint,
    last-updated:        uint      ;; block height
  }
)

;; Contract award proposals (one per request)
(define-map contract-awards
  uint   ;; award-id
  {
    request-id:         uint,
    winning-supplier:   principal,
    winning-bid-amount: uint,
    proposed-by:        principal,
    status:             uint,
    approval-count:     uint,
    proposed-at:        uint,      ;; block height
    executed-at:        (optional uint)
  }
)

;; Tracks which signers have approved a given award
(define-map award-approvals
  { award-id: uint, signer: principal }
  bool
)

;; Maps a request-id to its award-id (enforces one award per request)
(define-map request-award-id
  uint   ;; request-id
  uint   ;; award-id
)

;; ============================================================
;; Private Helpers
;; ============================================================

(define-private (is-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-active-signer)
  (match (map-get? authorized-signers tx-sender)
    data (get active data)
    false
  )
)

;; Initializes reputation entry for a supplier on their first interaction.
;; No-op if the entry already exists.
(define-private (initialize-reputation (supplier principal))
  (if (is-none (map-get? supplier-reputation supplier))
    (map-set supplier-reputation supplier
      {
        score:               INITIAL-REPUTATION,
        total-bids:          u0,
        awarded-contracts:   u0,
        completed-contracts: u0,
        last-updated:        stacks-block-height
      })
    true
  )
)

;; Clamps a uint addition to MAX-SCORE
(define-private (clamp-add (base uint) (delta uint))
  (if (<= (+ base delta) MAX-SCORE)
    (+ base delta)
    MAX-SCORE)
)

;; Clamps a uint subtraction to 0
(define-private (clamp-sub (base uint) (delta uint))
  (if (>= base delta)
    (- base delta)
    u0)
)

;; ============================================================
;; Public Functions - Signer Administration
;; ============================================================

;; Add a new authorized DAO signer (owner only).
(define-public (add-signer (new-signer principal))
  (begin
    (asserts! (is-owner) ERR-NOT-OWNER)
    (asserts! (is-none (map-get? authorized-signers new-signer)) ERR-SIGNER-ALREADY-EXISTS)
    (map-set authorized-signers new-signer { active: true, added-at: stacks-block-height })
    (var-set signer-count (+ (var-get signer-count) u1))
    (ok true)
  )
)

;; Deactivate an existing DAO signer (owner only).
(define-public (remove-signer (signer principal))
  (let ((data (unwrap! (map-get? authorized-signers signer) ERR-SIGNER-NOT-FOUND)))
    (asserts! (is-owner) ERR-NOT-OWNER)
    (asserts! (get active data) ERR-SIGNER-NOT-FOUND)
    (map-set authorized-signers signer (merge data { active: false }))
    (var-set signer-count (- (var-get signer-count) u1))
    (ok true)
  )
)

;; Update the multi-sig approval threshold for executing awards (owner only).
(define-public (set-required-approvals (new-threshold uint))
  (begin
    (asserts! (is-owner) ERR-NOT-OWNER)
    (asserts! (> new-threshold u0) ERR-INVALID-THRESHOLD)
    (var-set required-approvals new-threshold)
    (ok true)
  )
)

;; ============================================================
;; Public Functions - Procurement Requests
;; ============================================================

;; Create a new procurement request.
;; `deadline` is a future block height after which bids are no longer accepted.
(define-public (create-procurement-request
    (title       (string-ascii 100))
    (description (string-ascii 500))
    (budget      uint)
    (deadline    uint))
  (let ((request-id (+ (var-get request-counter) u1)))
    (asserts! (> budget u0) ERR-INVALID-AMOUNT)
    (asserts! (> deadline stacks-block-height) ERR-DEADLINE-PASSED)
    (map-set procurement-requests request-id
      {
        title:       title,
        description: description,
        budget:      budget,
        requester:   tx-sender,
        status:      STATUS-OPEN,
        deadline:    deadline,
        bid-count:   u0,
        created-at:  stacks-block-height
      })
    (var-set request-counter request-id)
    (ok request-id)
  )
)

;; Close an open or evaluating request (owner or original requester only).
;; Cannot close an already-awarded or already-closed request.
(define-public (close-request (request-id uint))
  (let ((request (unwrap! (map-get? procurement-requests request-id) ERR-REQUEST-NOT-FOUND)))
    (asserts! (or (is-owner) (is-eq tx-sender (get requester request))) ERR-NOT-AUTHORIZED)
    (asserts!
      (not (or (is-eq (get status request) STATUS-AWARDED)
               (is-eq (get status request) STATUS-CLOSED)))
      ERR-REQUEST-CLOSED)
    (map-set procurement-requests request-id (merge request { status: STATUS-CLOSED }))
    (ok true)
  )
)

;; ============================================================
;; Public Functions - Bidding
;; ============================================================

;; Submit a bid on an open procurement request.
;; `proposal-hash` is the SHA-256 hash of the supplier's off-chain proposal document.
;; Each supplier may only submit one bid per request.
(define-public (submit-bid
    (request-id    uint)
    (amount        uint)
    (proposal-hash (buff 32)))
  (let (
    (request  (unwrap! (map-get? procurement-requests request-id) ERR-REQUEST-NOT-FOUND))
    (bid-key  { request-id: request-id, supplier: tx-sender })
  )
    (asserts! (is-eq (get status request) STATUS-OPEN) ERR-REQUEST-CLOSED)
    (asserts! (< stacks-block-height (get deadline request))  ERR-DEADLINE-PASSED)
    (asserts! (> amount u0)                            ERR-INVALID-AMOUNT)
    (asserts! (<= amount (get budget request))         ERR-INVALID-AMOUNT)
    (asserts! (is-none (map-get? bids bid-key))        ERR-BID-ALREADY-EXISTS)
    ;; Ensure supplier has a reputation entry
    (initialize-reputation tx-sender)
    ;; Record the bid
    (map-set bids bid-key
      {
        amount:        amount,
        proposal-hash: proposal-hash,
        status:        BID-ACTIVE,
        submitted-at:  stacks-block-height,
        reviewed-by:   none
      })
    ;; Update request bid count
    (map-set procurement-requests request-id
      (merge request { bid-count: (+ (get bid-count request) u1) }))
    ;; Increment supplier's total-bids counter
    (let ((rep (unwrap-panic (map-get? supplier-reputation tx-sender))))
      (map-set supplier-reputation tx-sender
        (merge rep { total-bids: (+ (get total-bids rep) u1) })))
    (ok true)
  )
)

;; Withdraw an active bid (supplier only, while request is still open).
(define-public (withdraw-bid (request-id uint))
  (let (
    (bid-key { request-id: request-id, supplier: tx-sender })
    (bid     (unwrap! (map-get? bids bid-key)                          ERR-BID-NOT-FOUND))
    (request (unwrap! (map-get? procurement-requests request-id)       ERR-REQUEST-NOT-FOUND))
  )
    (asserts! (is-eq (get status bid)     BID-ACTIVE)   ERR-BID-NOT-ACTIVE)
    (asserts! (is-eq (get status request) STATUS-OPEN)  ERR-REQUEST-CLOSED)
    (map-set bids bid-key (merge bid { status: BID-WITHDRAWN }))
    (ok true)
  )
)

;; ============================================================
;; Public Functions - Bid Evaluation (Signers)
;; ============================================================

;; An authorized signer reviews an active bid, marking it either
;; UNDER-REVIEW (accepted for further consideration) or REJECTED.
(define-public (evaluate-bid
    (request-id uint)
    (supplier   principal)
    (accepted   bool))
  (let (
    (bid-key { request-id: request-id, supplier: supplier })
    (bid     (unwrap! (map-get? bids bid-key)                    ERR-BID-NOT-FOUND))
    (request (unwrap! (map-get? procurement-requests request-id) ERR-REQUEST-NOT-FOUND))
  )
    (asserts! (is-active-signer) ERR-NOT-AUTHORIZED)
    (asserts!
      (or (is-eq (get status request) STATUS-OPEN)
          (is-eq (get status request) STATUS-EVALUATING))
      ERR-REQUEST-CLOSED)
    (asserts! (is-eq (get status bid) BID-ACTIVE) ERR-BID-NOT-ACTIVE)
    ;; Transition request into evaluating state
    (map-set procurement-requests request-id
      (merge request { status: STATUS-EVALUATING }))
    ;; Update the bid status
    (map-set bids bid-key
      (merge bid {
        status:      (if accepted BID-UNDER-REVIEW BID-REJECTED),
        reviewed-by: (some tx-sender)
      }))
    (ok true)
  )
)

;; ============================================================
;; Public Functions - Multi-sig Award Process
;; ============================================================

;; Propose awarding the contract to a specific supplier.
;; Only one award proposal is allowed per request.
;; The proposing signer's approval is recorded automatically (counts as 1).
(define-public (propose-award (request-id uint) (winning-supplier principal))
  (let (
    (award-id    (+ (var-get award-counter) u1))
    (request     (unwrap! (map-get? procurement-requests request-id)                        ERR-REQUEST-NOT-FOUND))
    (bid-key     { request-id: request-id, supplier: winning-supplier })
    (winning-bid (unwrap! (map-get? bids bid-key)                                           ERR-BID-NOT-FOUND))
  )
    (asserts! (is-active-signer) ERR-NOT-AUTHORIZED)
    (asserts!
      (or (is-eq (get status request) STATUS-OPEN)
          (is-eq (get status request) STATUS-EVALUATING))
      ERR-REQUEST-CLOSED)
    (asserts!
      (or (is-eq (get status winning-bid) BID-ACTIVE)
          (is-eq (get status winning-bid) BID-UNDER-REVIEW))
      ERR-BID-NOT-ACTIVE)
    (asserts! (is-none (map-get? request-award-id request-id)) ERR-AWARD-ALREADY-EXISTS)
    ;; Create the award record
    (map-set contract-awards award-id
      {
        request-id:         request-id,
        winning-supplier:   winning-supplier,
        winning-bid-amount: (get amount winning-bid),
        proposed-by:        tx-sender,
        status:             AWARD-PENDING,
        approval-count:     u1,
        proposed-at:        stacks-block-height,
        executed-at:        none
      })
    ;; Auto-approve for the proposer
    (map-set award-approvals { award-id: award-id, signer: tx-sender } true)
    ;; Link award to request
    (map-set request-award-id request-id award-id)
    (var-set award-counter award-id)
    (ok award-id)
  )
)

;; A DAO signer approves a pending award proposal.
;; Returns the new total approval count.
(define-public (approve-award (award-id uint))
  (let (
    (award        (unwrap! (map-get? contract-awards award-id) ERR-AWARD-NOT-FOUND))
    (approval-key { award-id: award-id, signer: tx-sender })
  )
    (asserts! (is-active-signer) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status award) AWARD-PENDING) ERR-AWARD-ALREADY-EXECUTED)
    (asserts! (is-none (map-get? award-approvals approval-key)) ERR-ALREADY-APPROVED)
    ;; Record approval
    (map-set award-approvals approval-key true)
    (let ((new-count (+ (get approval-count award) u1)))
      (map-set contract-awards award-id (merge award { approval-count: new-count }))
      (ok new-count)
    )
  )
)

;; Execute a fully-approved award once the threshold is met.
;; Can be called by any active signer or the owner.
;; Updates request status, bid status, and supplier's awarded-contracts counter.
(define-public (execute-award (award-id uint))
  (let (
    (award      (unwrap! (map-get? contract-awards award-id)                 ERR-AWARD-NOT-FOUND))
    (request-id (get request-id award))
    (request    (unwrap! (map-get? procurement-requests request-id)          ERR-REQUEST-NOT-FOUND))
    (supplier   (get winning-supplier award))
    (bid-key    { request-id: request-id, supplier: supplier })
  )
    (asserts! (or (is-active-signer) (is-owner)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status award) AWARD-PENDING)                    ERR-AWARD-ALREADY-EXECUTED)
    (asserts! (>= (get approval-count award) (var-get required-approvals)) ERR-INSUFFICIENT-APPROVALS)
    ;; Finalize award record
    (map-set contract-awards award-id
      (merge award { status: AWARD-EXECUTED, executed-at: (some stacks-block-height) }))
    ;; Transition procurement request to AWARDED
    (map-set procurement-requests request-id (merge request { status: STATUS-AWARDED }))
    ;; Mark winning bid as ACCEPTED
    (match (map-get? bids bid-key)
      bid (map-set bids bid-key (merge bid { status: BID-ACCEPTED }))
      false
    )
    ;; Update supplier reputation - ensure entry exists, then increment awarded-contracts
    (initialize-reputation supplier)
    (let ((rep (unwrap-panic (map-get? supplier-reputation supplier))))
      (map-set supplier-reputation supplier
        (merge rep {
          awarded-contracts: (+ (get awarded-contracts rep) u1),
          last-updated:      stacks-block-height
        })))
    (ok true)
  )
)

;; ============================================================
;; Public Functions - Reputation Management
;; ============================================================

;; Update a supplier's reputation score after a contract interaction.
;; `score-delta` is a signed integer (+/- up to 100).
;; `completed` marks an additional completed contract if true.
;; Only authorized signers may call this function.
(define-public (update-supplier-reputation
    (supplier    principal)
    (score-delta int)
    (completed   bool))
  (let ((rep (unwrap! (map-get? supplier-reputation supplier) ERR-SUPPLIER-NOT-FOUND)))
    (asserts! (is-active-signer) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= score-delta -100) (<= score-delta 100)) ERR-INVALID-SCORE-DELTA)
    (let (
      (current (get score rep))
      (new-score
        (if (< score-delta 0)
          (clamp-sub current (to-uint (- 0 score-delta)))
          (clamp-add current (to-uint score-delta))
        )
      )
    )
      (map-set supplier-reputation supplier
        (merge rep {
          score:               new-score,
          completed-contracts: (if completed
                                 (+ (get completed-contracts rep) u1)
                                 (get completed-contracts rep)),
          last-updated:        stacks-block-height
        }))
      (ok new-score)
    )
  )
)

;; ============================================================
;; Read-Only Functions
;; ============================================================

;; Retrieve full procurement request details.
(define-read-only (get-procurement-request (request-id uint))
  (map-get? procurement-requests request-id)
)

;; Retrieve a specific bid.
(define-read-only (get-bid (request-id uint) (supplier principal))
  (map-get? bids { request-id: request-id, supplier: supplier })
)

;; Retrieve a supplier's full reputation profile.
(define-read-only (get-supplier-reputation (supplier principal))
  (map-get? supplier-reputation supplier)
)

;; Retrieve an award record by ID.
(define-read-only (get-award (award-id uint))
  (map-get? contract-awards award-id)
)

;; Retrieve the award associated with a given request.
(define-read-only (get-request-award (request-id uint))
  (match (map-get? request-award-id request-id)
    aid (map-get? contract-awards aid)
    none
  )
)

;; Check whether a specific signer has approved a given award.
(define-read-only (has-approved-award (award-id uint) (signer principal))
  (default-to false (map-get? award-approvals { award-id: award-id, signer: signer }))
)

;; Check whether an address is a currently active DAO signer.
(define-read-only (is-authorized-signer (address principal))
  (match (map-get? authorized-signers address)
    data (get active data)
    false
  )
)

;; Return the current approval threshold required to execute an award.
(define-read-only (get-required-approvals)
  (var-get required-approvals)
)

;; Return the total number of active signers.
(define-read-only (get-signer-count)
  (var-get signer-count)
)

;; Return the latest procurement request ID (total count).
(define-read-only (get-request-counter)
  (var-get request-counter)
)

;; Return the latest award ID (total count).
(define-read-only (get-award-counter)
  (var-get award-counter)
)

;; Return the contract owner's principal.
(define-read-only (get-contract-owner)
  CONTRACT-OWNER
)
