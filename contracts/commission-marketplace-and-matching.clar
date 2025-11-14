;; Commission Marketplace and Matching Contract
;; Platform for clarinetists to commission new works from composers
;; Handles commission postings, composer matching, negotiations, and escrow payments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-insufficient-funds (err u106))
(define-constant err-milestone-not-found (err u107))
(define-constant err-invalid-milestone (err u108))

;; Commission status types
(define-constant status-open u1)
(define-constant status-in-negotiation u2)
(define-constant status-active u3)
(define-constant status-completed u4)
(define-constant status-cancelled u5)

;; Data Variables
(define-data-var commission-nonce uint u0)
(define-data-var composer-profile-nonce uint u0)
(define-data-var contract-nonce uint u0)
(define-data-var platform-fee-percentage uint u5) ;; 5% platform fee

;; Commission posting data structure
(define-map commissions
  { commission-id: uint }
  {
    clarinetist: principal,
    title: (string-ascii 100),
    description: (string-utf8 500),
    budget: uint,
    timeline-weeks: uint,
    technical-level: (string-ascii 20),
    aesthetic-preference: (string-ascii 50),
    status: uint,
    selected-composer: (optional principal),
    created-at: uint
  }
)

;; Composer profile data structure
(define-map composer-profiles
  { composer: principal }
  {
    name: (string-utf8 100),
    bio: (string-utf8 500),
    specialization: (string-ascii 50),
    portfolio-uri: (string-ascii 200),
    audio-samples-uri: (string-ascii 200),
    years-experience: uint,
    completed-commissions: uint,
    average-rating: uint,
    active: bool
  }
)

;; Commission applications from composers
(define-map commission-applications
  { commission-id: uint, composer: principal }
  {
    proposal: (string-utf8 500),
    proposed-fee: uint,
    estimated-timeline: uint,
    portfolio-reference: (string-ascii 200),
    applied-at: uint,
    status: (string-ascii 20)
  }
)

;; Contract terms for accepted commissions
(define-map commission-contracts
  { contract-id: uint }
  {
    commission-id: uint,
    clarinetist: principal,
    composer: principal,
    total-fee: uint,
    milestone-count: uint,
    rights-type: (string-ascii 50),
    premiere-required: bool,
    created-at: uint,
    status: uint
  }
)

;; Milestone payments within a contract
(define-map milestones
  { contract-id: uint, milestone-number: uint }
  {
    description: (string-utf8 200),
    amount: uint,
    due-date: uint,
    completed: bool,
    paid: bool
  }
)

;; Escrow for milestone payments
(define-map escrow-balances
  { contract-id: uint }
  { balance: uint }
)

;; Testimonials and ratings
(define-map testimonials
  { commission-id: uint }
  {
    from-clarinetist: (optional (string-utf8 300)),
    from-composer: (optional (string-utf8 300)),
    rating-clarinetist: (optional uint),
    rating-composer: (optional uint),
    created-at: uint
  }
)

;; Read-only functions

(define-read-only (get-commission (commission-id uint))
  (map-get? commissions { commission-id: commission-id })
)

(define-read-only (get-composer-profile (composer principal))
  (map-get? composer-profiles { composer: composer })
)

(define-read-only (get-application (commission-id uint) (composer principal))
  (map-get? commission-applications { commission-id: commission-id, composer: composer })
)

(define-read-only (get-contract (contract-id uint))
  (map-get? commission-contracts { contract-id: contract-id })
)

(define-read-only (get-milestone (contract-id uint) (milestone-number uint))
  (map-get? milestones { contract-id: contract-id, milestone-number: milestone-number })
)

(define-read-only (get-escrow-balance (contract-id uint))
  (default-to { balance: u0 } (map-get? escrow-balances { contract-id: contract-id }))
)

(define-read-only (get-platform-fee-percentage)
  (ok (var-get platform-fee-percentage))
)

;; Public functions

;; Create composer profile
(define-public (create-composer-profile
    (name (string-utf8 100))
    (bio (string-utf8 500))
    (specialization (string-ascii 50))
    (portfolio-uri (string-ascii 200))
    (audio-samples-uri (string-ascii 200))
    (years-experience uint))
  (let
    ((composer tx-sender))
    (asserts! (is-none (map-get? composer-profiles { composer: composer })) err-already-exists)
    (ok (map-set composer-profiles
      { composer: composer }
      {
        name: name,
        bio: bio,
        specialization: specialization,
        portfolio-uri: portfolio-uri,
        audio-samples-uri: audio-samples-uri,
        years-experience: years-experience,
        completed-commissions: u0,
        average-rating: u0,
        active: true
      }
    ))
  )
)

;; Post a new commission opportunity
(define-public (post-commission
    (title (string-ascii 100))
    (description (string-utf8 500))
    (budget uint)
    (timeline-weeks uint)
    (technical-level (string-ascii 20))
    (aesthetic-preference (string-ascii 50)))
  (let
    ((commission-id (+ (var-get commission-nonce) u1))
     (clarinetist tx-sender))
    (asserts! (> budget u0) err-invalid-amount)
    (map-set commissions
      { commission-id: commission-id }
      {
        clarinetist: clarinetist,
        title: title,
        description: description,
        budget: budget,
        timeline-weeks: timeline-weeks,
        technical-level: technical-level,
        aesthetic-preference: aesthetic-preference,
        status: status-open,
        selected-composer: none,
        created-at: burn-block-height
      }
    )
    (var-set commission-nonce commission-id)
    (ok commission-id)
  )
)

;; Apply for a commission as a composer
(define-public (apply-for-commission
    (commission-id uint)
    (proposal (string-utf8 500))
    (proposed-fee uint)
    (estimated-timeline uint)
    (portfolio-reference (string-ascii 200)))
  (let
    ((commission (unwrap! (map-get? commissions { commission-id: commission-id }) err-not-found))
     (composer tx-sender)
     (profile (unwrap! (map-get? composer-profiles { composer: composer }) err-unauthorized)))
    (asserts! (is-eq (get status commission) status-open) err-invalid-status)
    (asserts! (> proposed-fee u0) err-invalid-amount)
    (asserts! (get active profile) err-unauthorized)
    (ok (map-set commission-applications
      { commission-id: commission-id, composer: composer }
      {
        proposal: proposal,
        proposed-fee: proposed-fee,
        estimated-timeline: estimated-timeline,
        portfolio-reference: portfolio-reference,
        applied-at: burn-block-height,
        status: "pending"
      }
    ))
  )
)

;; Select a composer and create contract
(define-public (select-composer-and-create-contract
    (commission-id uint)
    (composer principal)
    (milestone-count uint)
    (rights-type (string-ascii 50))
    (premiere-required bool))
  (let
    ((commission (unwrap! (map-get? commissions { commission-id: commission-id }) err-not-found))
     (application (unwrap! (map-get? commission-applications { commission-id: commission-id, composer: composer }) err-not-found))
     (contract-id (+ (var-get contract-nonce) u1))
     (clarinetist tx-sender))
    (asserts! (is-eq (get clarinetist commission) clarinetist) err-unauthorized)
    (asserts! (is-eq (get status commission) status-open) err-invalid-status)
    (asserts! (> milestone-count u0) err-invalid-milestone)
    ;; Update commission status
    (map-set commissions
      { commission-id: commission-id }
      (merge commission { status: status-in-negotiation, selected-composer: (some composer) })
    )
    ;; Create contract
    (map-set commission-contracts
      { contract-id: contract-id }
      {
        commission-id: commission-id,
        clarinetist: clarinetist,
        composer: composer,
        total-fee: (get proposed-fee application),
        milestone-count: milestone-count,
        rights-type: rights-type,
        premiere-required: premiere-required,
        created-at: burn-block-height,
        status: status-in-negotiation
      }
    )
    (var-set contract-nonce contract-id)
    (ok contract-id)
  )
)

;; Add milestone to contract
(define-public (add-milestone
    (contract-id uint)
    (milestone-number uint)
    (description (string-utf8 200))
    (amount uint)
    (due-date uint))
  (let
    ((contract (unwrap! (map-get? commission-contracts { contract-id: contract-id }) err-not-found)))
    (asserts! (is-eq (get clarinetist contract) tx-sender) err-unauthorized)
    (asserts! (<= milestone-number (get milestone-count contract)) err-invalid-milestone)
    (asserts! (> amount u0) err-invalid-amount)
    (ok (map-set milestones
      { contract-id: contract-id, milestone-number: milestone-number }
      {
        description: description,
        amount: amount,
        due-date: due-date,
        completed: false,
        paid: false
      }
    ))
  )
)

;; Fund escrow for contract
(define-public (fund-escrow (contract-id uint) (amount uint))
  (let
    ((contract (unwrap! (map-get? commission-contracts { contract-id: contract-id }) err-not-found))
     (current-balance (get balance (get-escrow-balance contract-id))))
    (asserts! (is-eq (get clarinetist contract) tx-sender) err-unauthorized)
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set escrow-balances
      { contract-id: contract-id }
      { balance: (+ current-balance amount) }
    )
    (ok true)
  )
)

;; Mark milestone as completed (by composer)
(define-public (complete-milestone (contract-id uint) (milestone-number uint))
  (let
    ((contract (unwrap! (map-get? commission-contracts { contract-id: contract-id }) err-not-found))
     (milestone (unwrap! (map-get? milestones { contract-id: contract-id, milestone-number: milestone-number }) err-milestone-not-found)))
    (asserts! (is-eq (get composer contract) tx-sender) err-unauthorized)
    (asserts! (not (get completed milestone)) err-invalid-status)
    (ok (map-set milestones
      { contract-id: contract-id, milestone-number: milestone-number }
      (merge milestone { completed: true })
    ))
  )
)

;; Release milestone payment (by clarinetist)
(define-public (release-milestone-payment (contract-id uint) (milestone-number uint))
  (let
    ((contract (unwrap! (map-get? commission-contracts { contract-id: contract-id }) err-not-found))
     (milestone (unwrap! (map-get? milestones { contract-id: contract-id, milestone-number: milestone-number }) err-milestone-not-found))
     (escrow (get-escrow-balance contract-id))
     (payment-amount (get amount milestone))
     (platform-fee (/ (* payment-amount (var-get platform-fee-percentage)) u100))
     (composer-payment (- payment-amount platform-fee)))
    (asserts! (is-eq (get clarinetist contract) tx-sender) err-unauthorized)
    (asserts! (get completed milestone) err-invalid-status)
    (asserts! (not (get paid milestone)) err-invalid-status)
    (asserts! (>= (get balance escrow) payment-amount) err-insufficient-funds)
    ;; Transfer payment to composer
    (try! (as-contract (stx-transfer? composer-payment tx-sender (get composer contract))))
    ;; Transfer platform fee to contract owner
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    ;; Update escrow balance
    (map-set escrow-balances
      { contract-id: contract-id }
      { balance: (- (get balance escrow) payment-amount) }
    )
    ;; Mark milestone as paid
    (map-set milestones
      { contract-id: contract-id, milestone-number: milestone-number }
      (merge milestone { paid: true })
    )
    (ok true)
  )
)

;; Add testimonial after commission completion
(define-public (add-testimonial
    (commission-id uint)
    (testimonial-text (string-utf8 300))
    (rating uint))
  (let
    ((commission (unwrap! (map-get? commissions { commission-id: commission-id }) err-not-found))
     (existing (map-get? testimonials { commission-id: commission-id })))
    (asserts! (<= rating u5) err-invalid-amount)
    (asserts! (is-eq (get status commission) status-completed) err-invalid-status)
    (if (is-eq tx-sender (get clarinetist commission))
      (ok (map-set testimonials
        { commission-id: commission-id }
        (merge
          (default-to { from-clarinetist: none, from-composer: none, rating-clarinetist: none, rating-composer: none, created-at: burn-block-height } existing)
          { from-clarinetist: (some testimonial-text), rating-composer: (some rating) }
        )
      ))
      (if (is-eq tx-sender (unwrap! (get selected-composer commission) err-unauthorized))
        (ok (map-set testimonials
          { commission-id: commission-id }
          (merge
            (default-to { from-clarinetist: none, from-composer: none, rating-clarinetist: none, rating-composer: none, created-at: burn-block-height } existing)
            { from-composer: (some testimonial-text), rating-clarinetist: (some rating) }
          )
        ))
        err-unauthorized
      )
    )
  )
)

;; Admin function to update platform fee
(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u20) err-invalid-amount)
    (ok (var-set platform-fee-percentage new-fee))
  )
)


;; title: commission-marketplace-and-matching
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

