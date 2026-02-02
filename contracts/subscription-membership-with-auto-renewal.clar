(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_INVALID_PLAN (err u101))
(define-constant ERR_INSUFFICIENT_FUNDS (err u102))
(define-constant ERR_ALREADY_SUBSCRIBED (err u103))
(define-constant ERR_NOT_SUBSCRIBED (err u104))
(define-constant ERR_SUBSCRIPTION_EXPIRED (err u105))
(define-constant ERR_INVALID_AMOUNT (err u106))
(define-constant ERR_PLAN_NOT_FOUND (err u107))
(define-constant ERR_INVALID_REFERRAL_CODE (err u108))
(define-constant ERR_SELF_REFERRAL (err u109))
(define-constant ERR_REFERRAL_CODE_EXISTS (err u110))
(define-constant ERR_GIFT_NOT_FOUND (err u111))
(define-constant ERR_GIFT_EXPIRED (err u112))
(define-constant ERR_GIFT_ALREADY_CLAIMED (err u113))
(define-constant ERR_NOT_GIFT_SENDER (err u114))

(define-constant PLAN_BASIC u1)
(define-constant PLAN_PREMIUM u2)
(define-constant PLAN_VIP u3)

(define-constant BASIC_PRICE u1000000)
(define-constant PREMIUM_PRICE u2500000)
(define-constant VIP_PRICE u5000000)

(define-constant BASIC_DURATION u2592000)
(define-constant PREMIUM_DURATION u7776000)
(define-constant VIP_DURATION u31536000)

(define-constant REFERRAL_DISCOUNT_PERCENT u20)
(define-constant REFERRAL_REWARD_PERCENT u10)

(define-constant GIFT_EXPIRY_DURATION u864000)

(define-data-var total-subscribers uint u0)
(define-data-var contract-balance uint u0)
(define-data-var auto-renewal-enabled bool true)
(define-data-var next-referral-id uint u1)
(define-data-var total-referral-rewards uint u0)
(define-data-var next-gift-id uint u1)
(define-data-var total-gifts-sent uint u0)
(define-data-var total-gifts-claimed uint u0)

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

(define-map referral-codes
  uint
  {
    referrer: principal,
    code-hash: (buff 32),
    referrals-count: uint,
    total-rewards: uint,
    created-at: uint
  }
)

(define-map user-referral-data
  principal
  {
    referral-code-id: (optional uint),
    referred-by: (optional principal),
    total-earned: uint,
    referrals-made: uint
  }
)

(define-map referral-leaderboard
  uint
  {
    user: principal,
    referrals: uint,
    rewards: uint
  }
)

(define-map gift-subscriptions
  uint
  {
    sender: principal,
    recipient: (optional principal),
    plan-id: uint,
    amount-paid: uint,
    created-at: uint,
    expires-at: uint,
    claimed: bool,
    claimed-at: (optional uint),
    message: (string-utf8 100)
  }
)

(define-map user-gift-stats
  principal
  {
    gifts-sent: uint,
    gifts-received: uint,
    total-spent: uint,
    total-received-value: uint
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

(define-private (calculate-discount (price uint))
  (/ (* price REFERRAL_DISCOUNT_PERCENT) u100)
)

(define-private (calculate-referral-reward (price uint))
  (/ (* price REFERRAL_REWARD_PERCENT) u100)
)

(define-private (generate-referral-hash (user principal) (timestamp uint))
  (keccak256 (concat (unwrap-panic (to-consensus-buff? user)) (unwrap-panic (to-consensus-buff? timestamp))))
)

(define-private (process-referral-reward (referrer principal) (reward-amount uint))
  (let ((current-data (default-to 
                        {referral-code-id: none, referred-by: none, total-earned: u0, referrals-made: u0}
                        (map-get? user-referral-data referrer))))
    (map-set user-referral-data referrer
      (merge current-data {
        total-earned: (+ (get total-earned current-data) reward-amount),
        referrals-made: (+ (get referrals-made current-data) u1)
      })
    )
    (var-set total-referral-rewards (+ (var-get total-referral-rewards) reward-amount))
  )
)

(define-private (update-gift-stats-sender (sender principal) (amount uint))
  (let ((current-stats (default-to 
                         {gifts-sent: u0, gifts-received: u0, total-spent: u0, total-received-value: u0}
                         (map-get? user-gift-stats sender))))
    (map-set user-gift-stats sender
      (merge current-stats {
        gifts-sent: (+ (get gifts-sent current-stats) u1),
        total-spent: (+ (get total-spent current-stats) amount)
      })
    )
  )
)

(define-private (update-gift-stats-recipient (recipient principal) (amount uint))
  (let ((current-stats (default-to 
                         {gifts-sent: u0, gifts-received: u0, total-spent: u0, total-received-value: u0}
                         (map-get? user-gift-stats recipient))))
    (map-set user-gift-stats recipient
      (merge current-stats {
        gifts-received: (+ (get gifts-received current-stats) u1),
        total-received-value: (+ (get total-received-value current-stats) amount)
      })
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

(define-public (subscribe-with-referral (plan-id uint) (auto-renew bool) (referral-code-id uint))
  (let ((plan-price (get-plan-price plan-id))
        (plan-duration (get-plan-duration plan-id))
        (current-time (get-block-time))
        (existing-subscription (map-get? user-subscriptions tx-sender))
        (referral-code (unwrap! (map-get? referral-codes referral-code-id) ERR_INVALID_REFERRAL_CODE))
        (referrer (get referrer referral-code))
        (discount (calculate-discount plan-price))
        (discounted-price (- plan-price discount))
        (referral-reward (calculate-referral-reward plan-price)))
    
    (asserts! (is-valid-plan plan-id) ERR_INVALID_PLAN)
    (asserts! (is-none existing-subscription) ERR_ALREADY_SUBSCRIBED)
    (asserts! (> plan-price u0) ERR_INVALID_AMOUNT)
    (asserts! (not (is-eq tx-sender referrer)) ERR_SELF_REFERRAL)
    
    (try! (stx-transfer? discounted-price tx-sender (as-contract tx-sender)))
    (try! (as-contract (stx-transfer? referral-reward tx-sender referrer)))
    
    (map-set user-subscriptions tx-sender
      {
        plan-id: plan-id,
        start-time: current-time,
        end-time: (+ current-time plan-duration),
        auto-renew: auto-renew,
        total-renewals: u0
      }
    )
    
    (map-set user-referral-data tx-sender
      (merge (default-to {referral-code-id: none, referred-by: none, total-earned: u0, referrals-made: u0}
                         (map-get? user-referral-data tx-sender))
             {referred-by: (some referrer)})
    )
    
    (map-set referral-codes referral-code-id
      (merge referral-code {
        referrals-count: (+ (get referrals-count referral-code) u1),
        total-rewards: (+ (get total-rewards referral-code) referral-reward)
      })
    )
    
    (process-referral-reward referrer referral-reward)
    (update-revenue plan-id discounted-price)
    (var-set total-subscribers (+ (var-get total-subscribers) u1))
    (var-set contract-balance (+ (var-get contract-balance) (- discounted-price referral-reward)))
    
    (ok {
      plan-id: plan-id,
      expires-at: (+ current-time plan-duration),
      auto-renew: auto-renew,
      discount-applied: discount,
      referrer: referrer
    })
  )
)

(define-public (create-referral-code)
  (let ((current-time (get-block-time))
        (referral-id (var-get next-referral-id))
        (existing-data (map-get? user-referral-data tx-sender))
        (code-hash (generate-referral-hash tx-sender current-time)))
    
    (asserts! (match existing-data
                some-data (is-none (get referral-code-id some-data))
                true) ERR_REFERRAL_CODE_EXISTS)
    
    (map-set referral-codes referral-id
      {
        referrer: tx-sender,
        code-hash: code-hash,
        referrals-count: u0,
        total-rewards: u0,
        created-at: current-time
      }
    )
    
    (map-set user-referral-data tx-sender
      (merge (default-to {referral-code-id: none, referred-by: none, total-earned: u0, referrals-made: u0}
                         existing-data)
             {referral-code-id: (some referral-id)})
    )
    
    (var-set next-referral-id (+ referral-id u1))
    
    (ok {
      referral-code-id: referral-id,
      code-hash: code-hash
    })
  )
)

(define-public (gift-subscription (plan-id uint) (recipient (optional principal)) (message (string-utf8 100)))
  (let ((plan-price (get-plan-price plan-id))
        (current-time (get-block-time))
        (gift-id (var-get next-gift-id))
        (expiry-time (+ current-time GIFT_EXPIRY_DURATION)))
    
    (asserts! (is-valid-plan plan-id) ERR_INVALID_PLAN)
    (asserts! (> plan-price u0) ERR_INVALID_AMOUNT)
    
    (try! (stx-transfer? plan-price tx-sender (as-contract tx-sender)))
    
    (map-set gift-subscriptions gift-id
      {
        sender: tx-sender,
        recipient: recipient,
        plan-id: plan-id,
        amount-paid: plan-price,
        created-at: current-time,
        expires-at: expiry-time,
        claimed: false,
        claimed-at: none,
        message: message
      }
    )
    
    (update-gift-stats-sender tx-sender plan-price)
    (var-set next-gift-id (+ gift-id u1))
    (var-set total-gifts-sent (+ (var-get total-gifts-sent) u1))
    (var-set contract-balance (+ (var-get contract-balance) plan-price))
    
    (ok {
      gift-id: gift-id,
      expires-at: expiry-time,
      plan-id: plan-id
    })
  )
)

(define-public (claim-gift-subscription (gift-id uint))
  (let ((gift (unwrap! (map-get? gift-subscriptions gift-id) ERR_GIFT_NOT_FOUND))
        (current-time (get-block-time))
        (plan-id (get plan-id gift))
        (plan-duration (get-plan-duration plan-id))
        (existing-subscription (map-get? user-subscriptions tx-sender)))
    
    (asserts! (not (get claimed gift)) ERR_GIFT_ALREADY_CLAIMED)
    (asserts! (<= current-time (get expires-at gift)) ERR_GIFT_EXPIRED)
    (asserts! (is-none existing-subscription) ERR_ALREADY_SUBSCRIBED)
    (asserts! (match (get recipient gift)
                some-recipient (is-eq tx-sender some-recipient)
                true) ERR_NOT_AUTHORIZED)
    
    (map-set gift-subscriptions gift-id
      (merge gift {
        claimed: true,
        claimed-at: (some current-time),
        recipient: (some tx-sender)
      })
    )
    
    (map-set user-subscriptions tx-sender
      {
        plan-id: plan-id,
        start-time: current-time,
        end-time: (+ current-time plan-duration),
        auto-renew: false,
        total-renewals: u0
      }
    )
    
    (update-gift-stats-recipient tx-sender (get amount-paid gift))
    (update-revenue plan-id (get amount-paid gift))
    (var-set total-subscribers (+ (var-get total-subscribers) u1))
    (var-set total-gifts-claimed (+ (var-get total-gifts-claimed) u1))
    
    (ok {
      plan-id: plan-id,
      expires-at: (+ current-time plan-duration),
      gifted-by: (get sender gift)
    })
  )
)

(define-public (cancel-gift-subscription (gift-id uint))
  (let ((gift (unwrap! (map-get? gift-subscriptions gift-id) ERR_GIFT_NOT_FOUND))
        (current-time (get-block-time))
        (refund-amount (get amount-paid gift)))
    
    (asserts! (is-eq tx-sender (get sender gift)) ERR_NOT_GIFT_SENDER)
    (asserts! (not (get claimed gift)) ERR_GIFT_ALREADY_CLAIMED)
    (asserts! (> current-time (get expires-at gift)) ERR_SUBSCRIPTION_EXPIRED)
    
    (try! (as-contract (stx-transfer? refund-amount tx-sender (get sender gift))))
    
    (map-delete gift-subscriptions gift-id)
    (var-set contract-balance (- (var-get contract-balance) refund-amount))
    
    (ok refund-amount)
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
    auto-renewal-enabled: (var-get auto-renewal-enabled),
    total-referral-rewards: (var-get total-referral-rewards),
    next-referral-id: (var-get next-referral-id),
    total-gifts-sent: (var-get total-gifts-sent),
    total-gifts-claimed: (var-get total-gifts-claimed),
    next-gift-id: (var-get next-gift-id)
  }
)

(define-read-only (get-gift-details (gift-id uint))
  (map-get? gift-subscriptions gift-id)
)

(define-read-only (get-user-gift-stats (user principal))
  (map-get? user-gift-stats user)
)

(define-read-only (check-gift-validity (gift-id uint))
  (match (map-get? gift-subscriptions gift-id)
    gift {
      exists: true,
      claimed: (get claimed gift),
      expired: (> (get-block-time) (get expires-at gift)),
      can-claim: (and (not (get claimed gift)) (<= (get-block-time) (get expires-at gift)))
    }
    {
      exists: false,
      claimed: false,
      expired: false,
      can-claim: false
    }
  )
)

(define-read-only (get-referral-code (referral-code-id uint))
  (map-get? referral-codes referral-code-id)
)

(define-read-only (get-user-referral-data (user principal))
  (map-get? user-referral-data user)
)

(define-read-only (get-referral-stats (user principal))
  (match (map-get? user-referral-data user)
    data (some {
      referral-code-id: (get referral-code-id data),
      total-earned: (get total-earned data),
      referrals-made: (get referrals-made data),
      referred-by: (get referred-by data)
    })
    none
  )
)

(define-read-only (get-user-profile (user principal))
  (let ((sub (map-get? user-subscriptions user))
       (ref (map-get? user-referral-data user))
       (gifts (map-get? user-gift-stats user))
       (plan (match sub
               s (map-get? subscription-plans (get plan-id s))
               none)))
    {
      has-subscription: (is-some sub),
      plan-id: (match sub s (get plan-id s) u0),
      plan-name: (match plan p (some (get name p)) none),
      expires-at: (match sub s (get end-time s) u0),
      auto-renew: (match sub s (get auto-renew s) false),
      is-active: (match sub s (>= (get end-time s) (get-block-time)) false),
      renewals: (match sub s (get total-renewals s) u0),
      referral-code-id: (match ref r (get referral-code-id r) none),
      rewards-earned: (match ref r (get total-earned r) u0),
      referrals-made: (match ref r (get referrals-made r) u0),
      referred-by: (match ref r (get referred-by r) none),
      gifts-sent: (match gifts g (get gifts-sent g) u0),
      gifts-received: (match gifts g (get gifts-received g) u0),
      total-spent: (match gifts g (get total-spent g) u0),
      total-received-value: (match gifts g (get total-received-value g) u0)
    }
  )
)

(define-read-only (calculate-referral-discount (plan-id uint))
  (let ((plan-price (get-plan-price plan-id)))
    {
      original-price: plan-price,
      discount-amount: (calculate-discount plan-price),
      discounted-price: (- plan-price (calculate-discount plan-price)),
      referrer-reward: (calculate-referral-reward plan-price)
    }
  )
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

(define-constant ERR_AUTO_RENEW_DISABLED (err u115))

(define-public (renew-for (user principal))
  (let ((subscription (unwrap! (map-get? user-subscriptions user) ERR_NOT_SUBSCRIBED))
        (plan-id (get plan-id subscription))
        (plan-price (get-plan-price plan-id))
        (plan-duration (get-plan-duration plan-id))
        (current-time (get-block-time))
        (end-time (get end-time subscription)))
    (asserts! (var-get auto-renewal-enabled) ERR_AUTO_RENEW_DISABLED)
    (asserts! (get auto-renew subscription) ERR_NOT_AUTHORIZED)
    (asserts! (>= current-time (- end-time u86400)) ERR_SUBSCRIPTION_EXPIRED)
    (try! (stx-transfer? plan-price tx-sender (as-contract tx-sender)))
    (map-set user-subscriptions user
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
      renewed-user: user,
      renewed-until: (+ end-time plan-duration),
      renewal-count: (+ (get total-renewals subscription) u1)
    })
  )
)

(define-public (upgrade-subscription (new-plan-id uint))
  (let ((subscription (unwrap! (map-get? user-subscriptions tx-sender) ERR_NOT_SUBSCRIBED))
        (current-plan-id (get plan-id subscription))
        (current-end-time (get end-time subscription))
        (current-time (get-block-time))
        (current-plan-price (get-plan-price current-plan-id))
        (current-plan-duration (get-plan-duration current-plan-id))
        (new-plan-price (get-plan-price new-plan-id))
        (new-plan-duration (get-plan-duration new-plan-id)))
    
    (asserts! (> current-end-time current-time) ERR_SUBSCRIPTION_EXPIRED)
    (asserts! (is-valid-plan new-plan-id) ERR_INVALID_PLAN)
    (asserts! (not (is-eq current-plan-id new-plan-id)) ERR_INVALID_PLAN)
    (asserts! (> current-plan-duration u0) ERR_INVALID_PLAN)
    
    (let ((remaining-time (- current-end-time current-time))
          (prorated-credit (/ (* current-plan-price remaining-time) current-plan-duration))
          (upgrade-cost (if (> new-plan-price prorated-credit)
                          (- new-plan-price prorated-credit)
                          u0)))
      
      (try! (stx-transfer? upgrade-cost tx-sender (as-contract tx-sender)))
      
      (map-set user-subscriptions tx-sender
        {
          plan-id: new-plan-id,
          start-time: current-time,
          end-time: (+ current-time new-plan-duration),
          auto-renew: (get auto-renew subscription),
          total-renewals: (get total-renewals subscription)
        }
      )
      
      (update-revenue new-plan-id upgrade-cost)
      (var-set contract-balance (+ (var-get contract-balance) upgrade-cost))
      
      (ok {
        old-plan-id: current-plan-id,
        new-plan-id: new-plan-id,
        cost: upgrade-cost,
        expires-at: (+ current-time new-plan-duration)
      })
    )
  )
)
