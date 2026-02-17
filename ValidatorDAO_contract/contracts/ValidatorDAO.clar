;; title: ValidatorDAO
;; version: 1.0.0
;; summary: Validator selection protocol with commitment bonding and slashing-based reputation mechanics
;; description:
;;   ValidatorDAO enables permissionless validator registration via STX bond deposits.
;;   Validators accumulate reputation through successful participation and lose reputation
;;   (and a portion of their bond) through slashing when they misbehave. A DAO governance
;;   layer allows token-weighted voting on slash proposals. Validators whose bond falls below
;;   the minimum threshold are automatically deactivated.

;; ============================================================
;; Traits
;; ============================================================

;; ============================================================
;; Constants
;; ============================================================

;; Contract owner / admin
(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED          (err u100))
(define-constant ERR-ALREADY-REGISTERED      (err u101))
(define-constant ERR-NOT-REGISTERED          (err u102))
(define-constant ERR-INSUFFICIENT-BOND       (err u103))
(define-constant ERR-VALIDATOR-INACTIVE      (err u104))
(define-constant ERR-PROPOSAL-NOT-FOUND      (err u105))
(define-constant ERR-PROPOSAL-ALREADY-VOTED  (err u106))
(define-constant ERR-PROPOSAL-CLOSED         (err u107))
(define-constant ERR-PROPOSAL-STILL-OPEN     (err u108))
(define-constant ERR-ZERO-AMOUNT             (err u109))
(define-constant ERR-SELF-SLASH              (err u110))
(define-constant ERR-ALREADY-ACTIVE          (err u111))
(define-constant ERR-BOND-BELOW-MIN          (err u112))
(define-constant ERR-NO-BOND-TO-WITHDRAW     (err u113))

;; Bond & reputation parameters
(define-constant MIN-BOND-AMOUNT     u1000000)   ;; 1 STX (in micro-STX)
(define-constant SLASH-PERCENTAGE   u20)          ;; 20 % of bond slashed per successful proposal
(define-constant REPUTATION-PER-EPOCH u10)        ;; reputation gained per active epoch (manual accrual)
(define-constant SLASH-REPUTATION-LOSS u50)       ;; reputation points deducted per slash

;; Proposal parameters
(define-constant PROPOSAL-VOTE-THRESHOLD u500000) ;; minimum total votes needed to pass a slash
(define-constant PROPOSAL-DURATION       u1440)   ;; ~10 days in blocks (144 blocks/day)

;; ============================================================
;; Data Variables
;; ============================================================

(define-data-var proposal-counter uint u0)
(define-data-var total-validators  uint u0)
(define-data-var treasury-balance  uint u0)

;; ============================================================
;; Data Maps
;; ============================================================

;; Core validator record
(define-map validators
  { validator: principal }
  {
    bond:          uint,    ;; current bonded micro-STX
    reputation:    uint,    ;; accumulated reputation score
    active:        bool,    ;; whether currently active
    slash-count:   uint,    ;; number of times slashed
    registered-at: uint     ;; block height at registration
  }
)

;; Tracks each principal's governance token balance (used for voting weight)
(define-map governance-tokens
  { holder: principal }
  { balance: uint }
)

;; Slash proposals
(define-map slash-proposals
  { proposal-id: uint }
  {
    proposer:      principal,
    target:        principal,
    reason:        (string-ascii 256),
    votes-for:     uint,
    votes-against: uint,
    created-at:    uint,
    closed:        bool,
    executed:      bool
  }
)

;; Prevent double-voting per proposal
(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  { voted: bool, weight: uint, support: bool }
)

;; ============================================================
;; Private Helpers
;; ============================================================

(define-private (is-active-validator (addr principal))
  (match (map-get? validators { validator: addr })
    entry (get active entry)
    false
  )
)

(define-private (get-bond (addr principal))
  (match (map-get? validators { validator: addr })
    entry (get bond entry)
    u0
  )
)

(define-private (get-token-balance (holder principal))
  (default-to u0
    (get balance (map-get? governance-tokens { holder: holder }))
  )
)

(define-private (calculate-slash-amount (bond uint))
  (/ (* bond SLASH-PERCENTAGE) u100)
)

;; ============================================================
;; Public Functions
;; ============================================================

;; ---------- Validator Registration ----------

;; Register as a validator by depositing a STX bond.
;; The caller must send at least MIN-BOND-AMOUNT micro-STX.
(define-public (register-validator)
  (let (
    (bond-amount (stx-get-balance tx-sender))
  )
    (asserts! (is-none (map-get? validators { validator: tx-sender })) ERR-ALREADY-REGISTERED)
    (asserts! (>= bond-amount MIN-BOND-AMOUNT) ERR-INSUFFICIENT-BOND)

    ;; Transfer bond to this contract
    (try! (stx-transfer? MIN-BOND-AMOUNT tx-sender (as-contract tx-sender)))

    (map-set validators
      { validator: tx-sender }
      {
        bond:          MIN-BOND-AMOUNT,
        reputation:    u0,
        active:        true,
        slash-count:   u0,
        registered-at: stacks-block-height
      }
    )
    (var-set total-validators (+ (var-get total-validators) u1))
    (ok true)
  )
)

;; Deposit additional STX to increase bond amount.
(define-public (increase-bond (amount uint))
  (let (
    (entry (unwrap! (map-get? validators { validator: tx-sender }) ERR-NOT-REGISTERED))
  )
    (asserts! (> amount u0) ERR-ZERO-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

    (map-set validators
      { validator: tx-sender }
      (merge entry { bond: (+ (get bond entry) amount) })
    )
    (ok true)
  )
)

;; Reactivate a deactivated validator (bond must be >= minimum).
(define-public (reactivate-validator)
  (let (
    (entry (unwrap! (map-get? validators { validator: tx-sender }) ERR-NOT-REGISTERED))
  )
    (asserts! (not (get active entry)) ERR-ALREADY-ACTIVE)
    (asserts! (>= (get bond entry) MIN-BOND-AMOUNT) ERR-BOND-BELOW-MIN)

    (map-set validators
      { validator: tx-sender }
      (merge entry { active: true })
    )
    (ok true)
  )
)

;; Deregister and withdraw remaining bond.
(define-public (deregister-validator)
  (let (
    (entry (unwrap! (map-get? validators { validator: tx-sender }) ERR-NOT-REGISTERED))
    (bond  (get bond entry))
  )
    (asserts! (> bond u0) ERR-NO-BOND-TO-WITHDRAW)

    ;; Mark inactive and zero out bond before transfer (reentrancy guard pattern)
    (map-set validators
      { validator: tx-sender }
      (merge entry { active: false, bond: u0 })
    )
    (var-set total-validators
      (if (> (var-get total-validators) u0)
        (- (var-get total-validators) u1)
        u0
      )
    )
    (try! (as-contract (stx-transfer? bond tx-sender tx-sender)))
    (ok bond)
  )
)

;; ---------- Reputation ----------

;; Manually accrue reputation for the calling validator (simulates an epoch reward).
;; In a production system this would be called by an authorized oracle or keeper.
(define-public (accrue-reputation)
  (let (
    (entry (unwrap! (map-get? validators { validator: tx-sender }) ERR-NOT-REGISTERED))
  )
    (asserts! (get active entry) ERR-VALIDATOR-INACTIVE)

    (map-set validators
      { validator: tx-sender }
      (merge entry { reputation: (+ (get reputation entry) REPUTATION-PER-EPOCH) })
    )
    (ok (+ (get reputation entry) REPUTATION-PER-EPOCH))
  )
)

;; ---------- Governance Tokens ----------

;; Mint governance tokens for a recipient (only contract owner).
(define-public (mint-governance-tokens (recipient principal) (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-ZERO-AMOUNT)
    (let (
      (current-bal (get-token-balance recipient))
    )
      (map-set governance-tokens
        { holder: recipient }
        { balance: (+ current-bal amount) }
      )
      (ok (+ current-bal amount))
    )
  )
)

;; ---------- Slash Proposals ----------

;; Open a slash proposal against a misbehaving validator.
;; The proposer must hold governance tokens.
(define-public (propose-slash (target principal) (reason (string-ascii 256)))
  (let (
    (proposer-tokens (get-token-balance tx-sender))
    (pid             (+ (var-get proposal-counter) u1))
  )
    (asserts! (> proposer-tokens u0) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq tx-sender target)) ERR-SELF-SLASH)
    (asserts! (is-some (map-get? validators { validator: target })) ERR-NOT-REGISTERED)

    (var-set proposal-counter pid)
    (map-set slash-proposals
      { proposal-id: pid }
      {
        proposer:      tx-sender,
        target:        target,
        reason:        reason,
        votes-for:     u0,
        votes-against: u0,
        created-at:    stacks-block-height,
        closed:        false,
        executed:      false
      }
    )
    (ok pid)
  )
)

;; Cast a vote on an open slash proposal.
;; Voting weight equals the caller's governance-token balance.
(define-public (vote-on-proposal (proposal-id uint) (support bool))
  (let (
    (proposal (unwrap! (map-get? slash-proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (weight   (get-token-balance tx-sender))
  )
    (asserts! (not (get closed proposal)) ERR-PROPOSAL-CLOSED)
    (asserts! (is-none (map-get? proposal-votes { proposal-id: proposal-id, voter: tx-sender }))
              ERR-PROPOSAL-ALREADY-VOTED)
    (asserts! (> weight u0) ERR-NOT-AUTHORIZED)
    (asserts! (<= stacks-block-height
                  (+ (get created-at proposal) PROPOSAL-DURATION))
              ERR-PROPOSAL-CLOSED)

    (map-set proposal-votes
      { proposal-id: proposal-id, voter: tx-sender }
      { voted: true, weight: weight, support: support }
    )

    (if support
      (map-set slash-proposals
        { proposal-id: proposal-id }
        (merge proposal { votes-for: (+ (get votes-for proposal) weight) })
      )
      (map-set slash-proposals
        { proposal-id: proposal-id }
        (merge proposal { votes-against: (+ (get votes-against proposal) weight) })
      )
    )
    (ok weight)
  )
)

;; Execute a closed/expired slash proposal.
;; Anyone may call this once the voting window has passed.
;; If votes-for >= PROPOSAL-VOTE-THRESHOLD and votes-for > votes-against, the slash is applied.
(define-public (execute-slash-proposal (proposal-id uint))
  (let (
    (proposal  (unwrap! (map-get? slash-proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (target    (get target proposal))
    (v-entry   (unwrap! (map-get? validators { validator: target }) ERR-NOT-REGISTERED))
  )
    (asserts! (not (get executed proposal)) ERR-PROPOSAL-CLOSED)
    (asserts! (> stacks-block-height (+ (get created-at proposal) PROPOSAL-DURATION))
              ERR-PROPOSAL-STILL-OPEN)

    ;; Mark proposal executed & closed regardless of outcome
    (map-set slash-proposals
      { proposal-id: proposal-id }
      (merge proposal { closed: true, executed: true })
    )

    ;; Determine outcome
    (if (and
          (>= (get votes-for proposal) PROPOSAL-VOTE-THRESHOLD)
          (> (get votes-for proposal) (get votes-against proposal))
        )
      ;; --- SLASH APPLIED ---
      (let (
        (slash-amt    (calculate-slash-amount (get bond v-entry)))
        (new-bond     (if (>= (get bond v-entry) slash-amt)
                        (- (get bond v-entry) slash-amt)
                        u0))
        (new-rep      (if (>= (get reputation v-entry) SLASH-REPUTATION-LOSS)
                        (- (get reputation v-entry) SLASH-REPUTATION-LOSS)
                        u0))
        (still-active (>= new-bond MIN-BOND-AMOUNT))
      )
        ;; Move slashed amount to treasury
        (var-set treasury-balance (+ (var-get treasury-balance) slash-amt))

        (map-set validators
          { validator: target }
          (merge v-entry {
            bond:        new-bond,
            reputation:  new-rep,
            active:      still-active,
            slash-count: (+ (get slash-count v-entry) u1)
          })
        )
        (ok { slashed: true, slash-amount: slash-amt, new-bond: new-bond, new-reputation: new-rep })
      )
      ;; --- SLASH REJECTED ---
      (ok { slashed: false, slash-amount: u0, new-bond: (get bond v-entry), new-reputation: (get reputation v-entry) })
    )
  )
)

;; ---------- Treasury ----------

;; Contract owner may withdraw accumulated treasury funds.
(define-public (withdraw-treasury (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= amount (var-get treasury-balance)) ERR-INSUFFICIENT-BOND)
    (asserts! (> amount u0) ERR-ZERO-AMOUNT)

    (var-set treasury-balance (- (var-get treasury-balance) amount))
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (ok amount)
  )
)

;; ============================================================
;; Read-Only Functions
;; ============================================================

;; Get full validator info
(define-read-only (get-validator (addr principal))
  (map-get? validators { validator: addr })
)

;; Get a slash proposal
(define-read-only (get-proposal (proposal-id uint))
  (map-get? slash-proposals { proposal-id: proposal-id })
)

;; Get a specific vote
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

;; Get governance token balance
(define-read-only (get-governance-balance (holder principal))
  (get-token-balance holder)
)

;; Get DAO-level statistics
(define-read-only (get-dao-stats)
  {
    total-validators: (var-get total-validators),
    proposal-count:   (var-get proposal-counter),
    treasury-balance: (var-get treasury-balance)
  }
)

;; Check whether a validator is currently active
(define-read-only (is-validator-active (addr principal))
  (is-active-validator addr)
)

;; Compute how much would be slashed from a given bond amount
(define-read-only (preview-slash-amount (bond uint))
  (calculate-slash-amount bond)
)
