;; title: bi-payouts
;; version: 1.0.0
;; summary: Business Interruption Payout Management System
;; description: Manages parametric insurance policies with automated payout calculation
;;              based on exposure-hours within policy radius. Implements tiered payout ladder.

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-unauthorized (err u300))
(define-constant err-invalid-policy (err u301))
(define-constant err-policy-not-found (err u302))
(define-constant err-policy-expired (err u303))
(define-constant err-policy-active (err u304))
(define-constant err-insufficient-funds (err u305))
(define-constant err-already-paid (err u306))
(define-constant err-invalid-tier (err u307))
(define-constant err-policy-not-started (err u308))

;; Minimum and maximum policy duration in blocks
(define-constant min-policy-duration u1440) ;; ~10 days
(define-constant max-policy-duration u52560) ;; ~365 days

;; Maximum coverage amount (in microSTX)
(define-constant max-coverage-amount u100000000000) ;; 100k STX

;; data vars
(define-data-var payout-admin principal contract-owner)
(define-data-var total-policies uint u0)
(define-data-var total-payouts uint u0)
(define-data-var total-payout-amount uint u0)

;; data maps
;; Policy registry
(define-map policies
  { policy-id: uint }
  {
    policyholder: principal,
    location-id: uint,
    center-lat: int,
    center-lon: int,
    radius-km: uint,
    start-block: uint,
    end-block: uint,
    coverage-amount: uint,
    premium-paid: uint,
    active: bool,
    settled: bool
  }
)

;; Payout tiers configuration (exposure-hours -> percentage)
(define-map payout-tiers
  { policy-id: uint, tier-level: uint }
  {
    min-exposure-hours: uint,
    max-exposure-hours: uint,
    payout-percentage: uint  ;; Stored as basis points (10000 = 100%)
  }
)

;; Policy settlement records
(define-map settlements
  { policy-id: uint }
  {
    total-exposure-hours: uint,
    tier-matched: uint,
    payout-amount: uint,
    settlement-block: uint,
    settlement-timestamp: uint,
    paid: bool
  }
)

;; Premium pool tracking
(define-map premium-pool
  { pool-id: uint }
  {
    total-collected: uint,
    total-paid-out: uint,
    active-policies: uint,
    pool-balance: uint
  }
)

;; Claim history for auditing
(define-map claim-history
  { policyholder: principal, claim-index: uint }
  {
    policy-id: uint,
    claim-amount: uint,
    claim-block: uint
  }
)

;; Administrative functions
(define-public (set-payout-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get payout-admin)) err-unauthorized)
    (ok (var-set payout-admin new-admin))
  )
)

;; Policy creation
(define-public (create-policy (policy-id uint) (location-id uint) (lat int) (lon int) 
                              (radius uint) (start uint) (end uint) (coverage uint) (premium uint))
  (begin
    (asserts! (< start end) err-invalid-policy)
    (asserts! (and (>= (- end start) min-policy-duration)
                   (<= (- end start) max-policy-duration)) err-invalid-policy)
    (asserts! (<= coverage max-coverage-amount) err-invalid-policy)
    (asserts! (> premium u0) err-invalid-policy)
    
    ;; Create the policy
    (map-set policies
      { policy-id: policy-id }
      {
        policyholder: tx-sender,
        location-id: location-id,
        center-lat: lat,
        center-lon: lon,
        radius-km: radius,
        start-block: start,
        end-block: end,
        coverage-amount: coverage,
        premium-paid: premium,
        active: true,
        settled: false
      }
    )
    
    (var-set total-policies (+ (var-get total-policies) u1))
    (ok true)
  )
)

;; Configure payout tiers for a policy
(define-public (set-payout-tier (policy-id uint) (tier-level uint) 
                                 (min-hours uint) (max-hours uint) (payout-pct uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
    )
    (asserts! (is-eq tx-sender (var-get payout-admin)) err-unauthorized)
    (asserts! (<= payout-pct u10000) err-invalid-tier)
    (asserts! (< min-hours max-hours) err-invalid-tier)
    
    (ok (map-set payout-tiers
      { policy-id: policy-id, tier-level: tier-level }
      {
        min-exposure-hours: min-hours,
        max-exposure-hours: max-hours,
        payout-percentage: payout-pct
      }
    ))
  )
)

;; Settlement and payout calculation
(define-public (settle-policy (policy-id uint) (exposure-hours uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
      (tier (determine-payout-tier policy-id exposure-hours))
      (payout (calculate-payout (get coverage-amount policy) tier exposure-hours))
    )
    (asserts! (is-eq tx-sender (var-get payout-admin)) err-unauthorized)
    (asserts! (get active policy) err-invalid-policy)
    (asserts! (not (get settled policy)) err-already-paid)
    (asserts! (>= stacks-block-height (get end-block policy)) err-policy-active)
    
    ;; Record settlement
    (map-set settlements
      { policy-id: policy-id }
      {
        total-exposure-hours: exposure-hours,
        tier-matched: tier,
        payout-amount: payout,
        settlement-block: stacks-block-height,
        settlement-timestamp: stacks-block-height,
        paid: false
      }
    )
    
    ;; Mark policy as settled
    (map-set policies
      { policy-id: policy-id }
      (merge policy { settled: true, active: false })
    )
    
    (ok payout)
  )
)

(define-public (execute-payout (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
      (settlement (unwrap! (map-get? settlements { policy-id: policy-id }) err-policy-not-found))
    )
    (asserts! (is-eq tx-sender (var-get payout-admin)) err-unauthorized)
    (asserts! (get settled policy) err-invalid-policy)
    (asserts! (not (get paid settlement)) err-already-paid)
    
    ;; Mark as paid
    (map-set settlements
      { policy-id: policy-id }
      (merge settlement { paid: true })
    )
    
    ;; Update counters
    (var-set total-payouts (+ (var-get total-payouts) u1))
    (var-set total-payout-amount (+ (var-get total-payout-amount) (get payout-amount settlement)))
    
    (ok (get payout-amount settlement))
  )
)

;; Helper functions
(define-private (determine-payout-tier (policy-id uint) (exposure-hours uint))
  ;; Simplified tier matching - returns tier level
  ;; In production, would iterate through tiers to find match
  (if (<= exposure-hours u24)
    u1
    (if (<= exposure-hours u72)
      u2
      (if (<= exposure-hours u168)
        u3
        (if (<= exposure-hours u336)
          u4
          u5
        )
      )
    )
  )
)

(define-private (calculate-payout (coverage uint) (tier uint) (exposure-hours uint))
  ;; Simplified payout calculation
  ;; Tier 1: 10%, Tier 2: 25%, Tier 3: 50%, Tier 4: 75%, Tier 5: 100%
  (if (is-eq tier u1)
    (/ (* coverage u1000) u10000)
    (if (is-eq tier u2)
      (/ (* coverage u2500) u10000)
      (if (is-eq tier u3)
        (/ (* coverage u5000) u10000)
        (if (is-eq tier u4)
          (/ (* coverage u7500) u10000)
          coverage
        )
      )
    )
  )
)

;; Read-only functions
(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-payout-tier (policy-id uint) (tier-level uint))
  (map-get? payout-tiers { policy-id: policy-id, tier-level: tier-level })
)

(define-read-only (get-settlement (policy-id uint))
  (map-get? settlements { policy-id: policy-id })
)

(define-read-only (is-policy-active (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy (ok (get active policy))
    (err err-policy-not-found)
  )
)

(define-read-only (is-policy-settled (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy (ok (get settled policy))
    (err err-policy-not-found)
  )
)

(define-read-only (get-total-policies)
  (ok (var-get total-policies))
)

(define-read-only (get-total-payouts)
  (ok (var-get total-payouts))
)

(define-read-only (get-total-payout-amount)
  (ok (var-get total-payout-amount))
)

(define-read-only (get-payout-admin)
  (ok (var-get payout-admin))
)

(define-read-only (estimate-payout (coverage uint) (exposure-hours uint))
  (let
    (
      (tier (determine-payout-tier u0 exposure-hours))
    )
    (ok (calculate-payout coverage tier exposure-hours))
  )
)

