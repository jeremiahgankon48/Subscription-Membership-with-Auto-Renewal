(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_INVALID_PLAN (err u101))
(define-constant ERR_INSUFFICIENT_FUNDS (err u102))
(define-constant ERR_ALREADY_SUBSCRIBED (err u103))
(define-constant ERR_NOT_SUBSCRIBED (err u104))
(define-constant ERR_SUBSCRIPTION_EXPIRED (err u105))
(define-constant ERR_INVALID_AMOUNT (err u106))
(define-constant ERR_PLAN_NOT_FOUND (err u107))

(define-constant PLAN_BASIC u1)
(define-constant PLAN_PREMIUM u2)
(define-constant PLAN_VIP u3)

(define-constant BASIC_PRICE u1000000)
(define-constant PREMIUM_PRICE u2500000)
(define-constant VIP_PRICE u5000000)

(define-constant BASIC_DURATION u2592000)
(define-constant PREMIUM_DURATION u7776000)
(define-constant VIP_DURATION u31536000)

(define-data-var total-subscribers uint u0)
(define-data-var contract-balance uint u0)
(define-data-var auto-renewal-enabled bool true)

(define-map subscription-plans
  uint
  {
    name: (string-ascii 20),
    price: uint,
    duration: uint,
    features: (list 5 (string-ascii 30)),
    active: bool
  }
)

(define-map user-subscriptions
  principal
  {
    plan-id: uint,
    start-time: uint,
    end-time: uint,
    auto-renew: bool,
    total-renewals: uint
  }
)

(define-map subscription-revenue
  uint
  {
    total-earned: uint,
    subscriber-count: uint
  }
)

(define-private (get-block-time)
  stacks-block-height
)

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (get-plan-price (plan-id uint))
  (if (is-eq plan-id PLAN_BASIC)
    BASIC_PRICE
    (if (is-eq plan-id PLAN_PREMIUM)
      PREMIUM_PRICE
      (if (is-eq plan-id PLAN_VIP)
        VIP_PRICE
        u0
      )
    )
  )
)

(define-private (get-plan-duration (plan-id uint))
  (if (is-eq plan-id PLAN_BASIC)
    BASIC_DURATION
    (if (is-eq plan-id PLAN_PREMIUM)
      PREMIUM_DURATION
      (if (is-eq plan-id PLAN_VIP)
        VIP_DURATION
        u0
      )
    )
  )
)

(define-private (is-valid-plan (plan-id uint))
  (or (is-eq plan-id PLAN_BASIC)
      (or (is-eq plan-id PLAN_PREMIUM)
          (is-eq plan-id PLAN_VIP)
      )
  )
)

(define-private (update-revenue (plan-id uint) (amount uint))
  (let ((current-revenue (default-to {total-earned: u0, subscriber-count: u0}
                                   (map-get? subscription-revenue plan-id))))
    (map-set subscription-revenue plan-id
      {
        total-earned: (+ (get total-earned current-revenue) amount),
        subscriber-count: (+ (get subscriber-count current-revenue) u1)
      }
    )
  )
)

(define-public (initialize-plans)
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (map-set subscription-plans PLAN_BASIC
      {
        name: "Basic",
        price: BASIC_PRICE,
        duration: BASIC_DURATION,
        features: (list "Access to basic content" "Email support" "Mobile app access"),
        active: true
      }
    )
    (map-set subscription-plans PLAN_PREMIUM
      {
        name: "Premium",
        price: PREMIUM_PRICE,
        duration: PREMIUM_DURATION,
        features: (list "All basic features" "Priority support" "Advanced analytics" "API access"),
        active: true
      }
    )
    (map-set subscription-plans PLAN_VIP
      {
        name: "VIP",
        price: VIP_PRICE,
        duration: VIP_DURATION,
        features: (list "All premium features" "24/7 phone support" "Custom integrations" "Dedicated account manager" "Beta features"),
        active: true
      }
    )
    (ok true)
  )
)

(define-public (subscribe (plan-id uint) (auto-renew bool))
  (let ((plan-price (get-plan-price plan-id))
        (plan-duration (get-plan-duration plan-id))
        (current-time (get-block-time))
        (existing-subscription (map-get? user-subscriptions tx-sender)))
    (asserts! (is-valid-plan plan-id) ERR_INVALID_PLAN)
    (asserts! (is-none existing-subscription) ERR_ALREADY_SUBSCRIBED)
    (asserts! (> plan-price u0) ERR_INVALID_AMOUNT)
    
    (try! (stx-transfer? plan-price tx-sender (as-contract tx-sender)))
    
    (map-set user-subscriptions tx-sender
      {
        plan-id: plan-id,
        start-time: current-time,
        end-time: (+ current-time plan-duration),
        auto-renew: auto-renew,
        total-renewals: u0
      }
    )
    
    (update-revenue plan-id plan-price)
    (var-set total-subscribers (+ (var-get total-subscribers) u1))
    (var-set contract-balance (+ (var-get contract-balance) plan-price))
    
    (ok {
      plan-id: plan-id,
      expires-at: (+ current-time plan-duration),
      auto-renew: auto-renew
    })
  )
)

(define-public (renew-subscription)
  (let ((subscription (unwrap! (map-get? user-subscriptions tx-sender) ERR_NOT_SUBSCRIBED))
        (plan-id (get plan-id subscription))
        (plan-price (get-plan-price plan-id))
        (plan-duration (get-plan-duration plan-id))
        (current-time (get-block-time))
        (end-time (get end-time subscription)))
    
    (asserts! (>= current-time (- end-time u86400)) ERR_SUBSCRIPTION_EXPIRED)
    
    (try! (stx-transfer? plan-price tx-sender (as-contract tx-sender)))
    
    (map-set user-subscriptions tx-sender
      {
        plan-id: plan-id,
        start-time: end-time,
        end-time: (+ end-time plan-duration),
        auto-renew: (get auto-renew subscription),
        total-renewals: (+ (get total-renewals subscription) u1)
      }
    )
    
    (update-revenue plan-id plan-price)
    (var-set contract-balance (+ (var-get contract-balance) plan-price))
    
    (ok {
      renewed-until: (+ end-time plan-duration),
      renewal-count: (+ (get total-renewals subscription) u1)
    })
  )
)

(define-public (cancel-subscription)
  (let ((subscription (unwrap! (map-get? user-subscriptions tx-sender) ERR_NOT_SUBSCRIBED)))
    (map-set user-subscriptions tx-sender
      (merge subscription {auto-renew: false})
    )
    (ok true)
  )
)

(define-public (update-auto-renew (enabled bool))
  (let ((subscription (unwrap! (map-get? user-subscriptions tx-sender) ERR_NOT_SUBSCRIBED)))
    (map-set user-subscriptions tx-sender
      (merge subscription {auto-renew: enabled})
    )
    (ok enabled)
  )
)

(define-read-only (is-subscribed (user principal))
  (match (map-get? user-subscriptions user)
    subscription (>= (get end-time subscription) (get-block-time))
    false
  )
)

(define-read-only (get-subscription-status (user principal))
  (match (map-get? user-subscriptions user)
    subscription (some {
      plan-id: (get plan-id subscription),
      expires-at: (get end-time subscription),
      auto-renew: (get auto-renew subscription),
      is-active: (>= (get end-time subscription) (get-block-time)),
      renewals: (get total-renewals subscription)
    })
    none
  )
)

(define-read-only (get-plan-details (plan-id uint))
  (map-get? subscription-plans plan-id)
)

(define-read-only (get-all-plans)
  (list
    (map-get? subscription-plans PLAN_BASIC)
    (map-get? subscription-plans PLAN_PREMIUM)
    (map-get? subscription-plans PLAN_VIP)
  )
)

(define-read-only (get-revenue-stats (plan-id uint))
  (map-get? subscription-revenue plan-id)
)

(define-read-only (get-contract-stats)
  {
    total-subscribers: (var-get total-subscribers),
    contract-balance: (var-get contract-balance),
    auto-renewal-enabled: (var-get auto-renewal-enabled)
  }
)

(define-read-only (check-access (user principal) (feature (string-ascii 30)))
  (match (map-get? user-subscriptions user)
    subscription (let ((is-active (>= (get end-time subscription) (get-block-time)))
                       (plan-id (get plan-id subscription)))
                   (and is-active
                        (match (map-get? subscription-plans plan-id)
                          plan (is-some (index-of (get features plan) feature))
                          false)))
    false
  )
)

(define-public (withdraw-funds (amount uint))
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (asserts! (<= amount (var-get contract-balance)) ERR_INSUFFICIENT_FUNDS)
    
    (try! (as-contract (stx-transfer? amount tx-sender CONTRACT_OWNER)))
    (var-set contract-balance (- (var-get contract-balance) amount))
    (ok amount)
  )
)

(define-public (toggle-auto-renewal-system (enabled bool))
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (var-set auto-renewal-enabled enabled)
    (ok enabled)
  )
)
