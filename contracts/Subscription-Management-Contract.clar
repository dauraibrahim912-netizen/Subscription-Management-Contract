(define-constant CONTRACT_OWNER tx-sender)

(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_INSUFFICIENT_BALANCE (err u104))
(define-constant ERR_SUBSCRIPTION_EXPIRED (err u105))
(define-constant ERR_ALREADY_CANCELLED (err u106))

(define-constant ERR_PROMO_NOT_FOUND (err u107))
(define-constant ERR_PROMO_EXPIRED (err u108))
(define-constant ERR_PROMO_LIMIT_REACHED (err u109))
(define-constant ERR_INVALID_DISCOUNT (err u110))

(define-map subscription-plans
  { plan-id: uint }
  {
    provider: principal,
    name: (string-ascii 64),
    price: uint,
    duration: uint,
    active: bool
  }
)

(define-map user-subscriptions
  { subscriber: principal, plan-id: uint }
  {
    start-block: uint,
    last-payment: uint,
    next-payment: uint,
    active: bool,
    auto-renew: bool
  }
)

(define-map plan-earnings
  { provider: principal, plan-id: uint }
  { total-earned: uint }
)

(define-data-var next-plan-id uint u1)

(define-public (create-subscription-plan (name (string-ascii 64)) (price uint) (duration uint))
  (let
    (
      (plan-id (var-get next-plan-id))
    )
    (asserts! (> price u0) ERR_INVALID_AMOUNT)
    (asserts! (> duration u0) ERR_INVALID_AMOUNT)
    (map-set subscription-plans
      { plan-id: plan-id }
      {
        provider: tx-sender,
        name: name,
        price: price,
        duration: duration,
        active: true
      }
    )
    (var-set next-plan-id (+ plan-id u1))
    (ok plan-id)
  )
)

(define-public (subscribe-to-plan (plan-id uint) (auto-renew bool))
  (let
    (
      (plan (unwrap! (map-get? subscription-plans { plan-id: plan-id }) ERR_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (get active plan) ERR_NOT_FOUND)
    (asserts! (is-none (map-get? user-subscriptions { subscriber: tx-sender, plan-id: plan-id })) ERR_ALREADY_EXISTS)
    (try! (stx-transfer? (get price plan) tx-sender (get provider plan)))
    (map-set user-subscriptions
      { subscriber: tx-sender, plan-id: plan-id }
      {
        start-block: current-block,
        last-payment: current-block,
        next-payment: (+ current-block (get duration plan)),
        active: true,
        auto-renew: auto-renew
      }
    )
    (map-set plan-earnings
      { provider: (get provider plan), plan-id: plan-id }
      { total-earned: (+ (default-to u0 (get total-earned (map-get? plan-earnings { provider: (get provider plan), plan-id: plan-id }))) (get price plan)) }
    )
    (ok true)
  )
)

(define-public (process-payment (subscriber principal) (plan-id uint))
  (let
    (
      (subscription (unwrap! (map-get? user-subscriptions { subscriber: subscriber, plan-id: plan-id }) ERR_NOT_FOUND))
      (plan (unwrap! (map-get? subscription-plans { plan-id: plan-id }) ERR_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (get active subscription) ERR_NOT_FOUND)
    (asserts! (get active plan) ERR_NOT_FOUND)
    (asserts! (>= current-block (get next-payment subscription)) ERR_SUBSCRIPTION_EXPIRED)
    (try! (as-contract (stx-transfer? (get price plan) subscriber (get provider plan))))
    (map-set user-subscriptions
      { subscriber: subscriber, plan-id: plan-id }
      (merge subscription {
        last-payment: current-block,
        next-payment: (+ current-block (get duration plan))
      })
    )
    (map-set plan-earnings
      { provider: (get provider plan), plan-id: plan-id }
      { total-earned: (+ (default-to u0 (get total-earned (map-get? plan-earnings { provider: (get provider plan), plan-id: plan-id }))) (get price plan)) }
    )
    (ok true)
  )
)

(define-public (cancel-subscription (plan-id uint))
  (let
    (
      (subscription (unwrap! (map-get? user-subscriptions { subscriber: tx-sender, plan-id: plan-id }) ERR_NOT_FOUND))
    )
    (asserts! (get active subscription) ERR_ALREADY_CANCELLED)
    (map-set user-subscriptions
      { subscriber: tx-sender, plan-id: plan-id }
      (merge subscription { active: false, auto-renew: false })
    )
    (ok true)
  )
)

(define-public (toggle-auto-renew (plan-id uint))
  (let
    (
      (subscription (unwrap! (map-get? user-subscriptions { subscriber: tx-sender, plan-id: plan-id }) ERR_NOT_FOUND))
    )
    (asserts! (get active subscription) ERR_NOT_FOUND)
    (map-set user-subscriptions
      { subscriber: tx-sender, plan-id: plan-id }
      (merge subscription { auto-renew: (not (get auto-renew subscription)) })
    )
    (ok (not (get auto-renew subscription)))
  )
)

(define-public (deactivate-plan (plan-id uint))
  (let
    (
      (plan (unwrap! (map-get? subscription-plans { plan-id: plan-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get provider plan)) ERR_UNAUTHORIZED)
    (map-set subscription-plans
      { plan-id: plan-id }
      (merge plan { active: false })
    )
    (ok true)
  )
)

(define-read-only (get-subscription-plan (plan-id uint))
  (map-get? subscription-plans { plan-id: plan-id })
)

(define-read-only (get-user-subscription (subscriber principal) (plan-id uint))
  (map-get? user-subscriptions { subscriber: subscriber, plan-id: plan-id })
)

(define-read-only (get-plan-earnings (provider principal) (plan-id uint))
  (default-to { total-earned: u0 } (map-get? plan-earnings { provider: provider, plan-id: plan-id }))
)

(define-read-only (is-subscription-active (subscriber principal) (plan-id uint))
  (match (map-get? user-subscriptions { subscriber: subscriber, plan-id: plan-id })
    subscription (get active subscription)
    false
  )
)

(define-read-only (get-subscription-status (subscriber principal) (plan-id uint))
  (let
    (
      (subscription (unwrap! (map-get? user-subscriptions { subscriber: subscriber, plan-id: plan-id }) ERR_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (ok {
      active: (get active subscription),
      blocks-until-next-payment: (if (> (get next-payment subscription) current-block)
                                    (- (get next-payment subscription) current-block)
                                    u0),
      auto-renew: (get auto-renew subscription),
      overdue: (and (get active subscription) (>= current-block (get next-payment subscription)))
    })
  )
)


(define-map subscription-metrics
  { plan-id: uint }
  {
    total-subscribers: uint,
    active-subscribers: uint,
    total-revenue: uint,
    avg-retention-blocks: uint,
    churn-count: uint
  }
)

(define-map provider-metrics
  { provider: principal }
  {
    total-plans: uint,
    total-subscribers: uint,
    monthly-revenue: uint,
    retention-rate: uint
  }
)

(define-map subscriber-analytics
  { subscriber: principal }
  {
    total-subscriptions: uint,
    active-subscriptions: uint,
    total-spent: uint,
    avg-subscription-length: uint,
    loyalty-score: uint
  }
)

(define-public (update-plan-metrics (plan-id uint) (revenue-delta uint) (subscriber-delta int) (churn-delta uint))
  (let
    (
      (plan (unwrap! (map-get? subscription-plans { plan-id: plan-id }) ERR_NOT_FOUND))
      (current-metrics (default-to 
        { total-subscribers: u0, active-subscribers: u0, total-revenue: u0, avg-retention-blocks: u0, churn-count: u0 }
        (map-get? subscription-metrics { plan-id: plan-id })))
    )
    (asserts! (is-eq tx-sender (get provider plan)) ERR_UNAUTHORIZED)
    (map-set subscription-metrics
      { plan-id: plan-id }
      {
        total-subscribers: (+ (get total-subscribers current-metrics) (if (> subscriber-delta 0) (to-uint subscriber-delta) u0)),
        active-subscribers: (if (>= subscriber-delta 0)
          (+ (get active-subscribers current-metrics) (to-uint subscriber-delta))
          (- (get active-subscribers current-metrics) (to-uint (* subscriber-delta -1)))),
        total-revenue: (+ (get total-revenue current-metrics) revenue-delta),
        avg-retention-blocks: (get avg-retention-blocks current-metrics),
        churn-count: (+ (get churn-count current-metrics) churn-delta)
      }
    )
    (ok true)
  )
)

(define-public (calculate-retention-rate (plan-id uint))
  (let
    (
      (metrics (unwrap! (map-get? subscription-metrics { plan-id: plan-id }) ERR_NOT_FOUND))
      (total-subs (get total-subscribers metrics))
      (churn (get churn-count metrics))
    )
    (if (> total-subs u0)
      (ok (- u100 (/ (* churn u100) total-subs)))
      (ok u0)
    )
  )
)

(define-read-only (get-plan-metrics (plan-id uint))
  (default-to 
    { total-subscribers: u0, active-subscribers: u0, total-revenue: u0, avg-retention-blocks: u0, churn-count: u0 }
    (map-get? subscription-metrics { plan-id: plan-id })
  )
)

(define-read-only (get-provider-summary (provider principal))
  (default-to
    { total-plans: u0, total-subscribers: u0, monthly-revenue: u0, retention-rate: u0 }
    (map-get? provider-metrics { provider: provider })
  )
)

(define-read-only (get-subscriber-insights (subscriber principal))
  (default-to
    { total-subscriptions: u0, active-subscriptions: u0, total-spent: u0, avg-subscription-length: u0, loyalty-score: u0 }
    (map-get? subscriber-analytics { subscriber: subscriber })
  )
)

(define-read-only (calculate-plan-performance (plan-id uint))
  (let
    (
      (metrics (get-plan-metrics plan-id))
      (revenue-per-sub (if (> (get active-subscribers metrics) u0)
        (/ (get total-revenue metrics) (get active-subscribers metrics))
        u0))
    )
    {
      revenue-efficiency: revenue-per-sub,
      subscriber-growth: (get total-subscribers metrics),
      churn-percentage: (if (> (get total-subscribers metrics) u0)
        (/ (* (get churn-count metrics) u100) (get total-subscribers metrics))
        u0)
    }
  )
)

(define-map promotional-codes
  { promo-code: (string-ascii 32) }
  {
    provider: principal,
    discount-percentage: uint,
    discount-fixed: uint,
    valid-until-block: uint,
    max-redemptions: uint,
    current-redemptions: uint,
    active: bool,
    plan-id: uint
  }
)

(define-map trial-periods
  { plan-id: uint }
  {
    trial-blocks: uint,
    trial-active: bool
  }
)

(define-public (create-promo-code (promo-code (string-ascii 32)) (plan-id uint) (discount-percentage uint) (discount-fixed uint) (valid-blocks uint) (max-redemptions uint))
  (let
    (
      (plan (unwrap! (map-get? subscription-plans { plan-id: plan-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get provider plan)) ERR_UNAUTHORIZED)
    (asserts! (or (and (> discount-percentage u0) (<= discount-percentage u100)) (> discount-fixed u0)) ERR_INVALID_DISCOUNT)
    (map-set promotional-codes
      { promo-code: promo-code }
      {
        provider: tx-sender,
        discount-percentage: discount-percentage,
        discount-fixed: discount-fixed,
        valid-until-block: (+ stacks-block-height valid-blocks),
        max-redemptions: max-redemptions,
        current-redemptions: u0,
        active: true,
        plan-id: plan-id
      }
    )
    (ok true)
  )
)

(define-public (set-trial-period (plan-id uint) (trial-blocks uint))
  (let
    (
      (plan (unwrap! (map-get? subscription-plans { plan-id: plan-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get provider plan)) ERR_UNAUTHORIZED)
    (map-set trial-periods
      { plan-id: plan-id }
      { trial-blocks: trial-blocks, trial-active: true }
    )
    (ok true)
  )
)

(define-public (subscribe-with-promo (plan-id uint) (promo-code (string-ascii 32)) (auto-renew bool))
  (let
    (
      (plan (unwrap! (map-get? subscription-plans { plan-id: plan-id }) ERR_NOT_FOUND))
      (promo (unwrap! (map-get? promotional-codes { promo-code: promo-code }) ERR_PROMO_NOT_FOUND))
      (current-block stacks-block-height)
      (trial (map-get? trial-periods { plan-id: plan-id }))
      (base-price (get price plan))
      (discounted-price (if (> (get discount-percentage promo) u0)
        (- base-price (/ (* base-price (get discount-percentage promo)) u100))
        (if (>= base-price (get discount-fixed promo)) (- base-price (get discount-fixed promo)) u0)))
      (final-price (if (and (is-some trial) (get trial-active (unwrap-panic trial)))
        u0
        discounted-price))
    )
    (asserts! (get active plan) ERR_NOT_FOUND)
    (asserts! (is-eq (get plan-id promo) plan-id) ERR_NOT_FOUND)
    (asserts! (get active promo) ERR_PROMO_NOT_FOUND)
    (asserts! (< current-block (get valid-until-block promo)) ERR_PROMO_EXPIRED)
    (asserts! (< (get current-redemptions promo) (get max-redemptions promo)) ERR_PROMO_LIMIT_REACHED)
    (asserts! (is-none (map-get? user-subscriptions { subscriber: tx-sender, plan-id: plan-id })) ERR_ALREADY_EXISTS)
    (if (> final-price u0)
      (try! (stx-transfer? final-price tx-sender (get provider plan)))
      true
    )
    (map-set user-subscriptions
      { subscriber: tx-sender, plan-id: plan-id }
      {
        start-block: current-block,
        last-payment: current-block,
        next-payment: (+ current-block (if (and (is-some trial) (get trial-active (unwrap-panic trial)))
          (get trial-blocks (unwrap-panic trial))
          (get duration plan))),
        active: true,
        auto-renew: auto-renew
      }
    )
    (map-set promotional-codes
      { promo-code: promo-code }
      (merge promo { current-redemptions: (+ (get current-redemptions promo) u1) })
    )
    (ok true)
  )
)

(define-read-only (get-promo-code (promo-code (string-ascii 32)))
  (map-get? promotional-codes { promo-code: promo-code })
)

(define-read-only (get-trial-info (plan-id uint))
  (map-get? trial-periods { plan-id: plan-id })
)


(define-constant ERR_GIFT_ALREADY_CLAIMED (err u111))

(define-map gifted-subscriptions
  { gift-id: uint }
  {
    gifter: principal,
    recipient: principal,
    plan-id: uint,
    gifted-at-block: uint,
    claimed: bool,
    revoked: bool
  }
)

(define-map gifter-stats
  { gifter: principal }
  {
    total-gifts-sent: uint,
    total-gifts-claimed: uint,
    total-amount-gifted: uint
  }
)

(define-data-var next-gift-id uint u1)

(define-public (gift-subscription (recipient principal) (plan-id uint))
  (let
    (
      (plan (unwrap! (map-get? subscription-plans { plan-id: plan-id }) ERR_NOT_FOUND))
      (gift-id (var-get next-gift-id))
      (current-stats (default-to { total-gifts-sent: u0, total-gifts-claimed: u0, total-amount-gifted: u0 }
        (map-get? gifter-stats { gifter: tx-sender })))
    )
    (asserts! (get active plan) ERR_NOT_FOUND)
    (asserts! (not (is-eq tx-sender recipient)) ERR_UNAUTHORIZED)
    (try! (stx-transfer? (get price plan) tx-sender (as-contract tx-sender)))
    (map-set gifted-subscriptions
      { gift-id: gift-id }
      {
        gifter: tx-sender,
        recipient: recipient,
        plan-id: plan-id,
        gifted-at-block: stacks-block-height,
        claimed: false,
        revoked: false
      }
    )
    (map-set gifter-stats
      { gifter: tx-sender }
      {
        total-gifts-sent: (+ (get total-gifts-sent current-stats) u1),
        total-gifts-claimed: (get total-gifts-claimed current-stats),
        total-amount-gifted: (+ (get total-amount-gifted current-stats) (get price plan))
      }
    )
    (var-set next-gift-id (+ gift-id u1))
    (ok gift-id)
  )
)

(define-public (claim-gifted-subscription (gift-id uint))
  (let
    (
      (gift (unwrap! (map-get? gifted-subscriptions { gift-id: gift-id }) ERR_NOT_FOUND))
      (plan (unwrap! (map-get? subscription-plans { plan-id: (get plan-id gift) }) ERR_NOT_FOUND))
      (gifter-data (unwrap! (map-get? gifter-stats { gifter: (get gifter gift) }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get recipient gift)) ERR_UNAUTHORIZED)
    (asserts! (not (get claimed gift)) ERR_GIFT_ALREADY_CLAIMED)
    (asserts! (not (get revoked gift)) ERR_NOT_FOUND)
    (asserts! (is-none (map-get? user-subscriptions { subscriber: tx-sender, plan-id: (get plan-id gift) })) ERR_ALREADY_EXISTS)
    (try! (as-contract (stx-transfer? (get price plan) tx-sender (get provider plan))))
    (map-set user-subscriptions
      { subscriber: tx-sender, plan-id: (get plan-id gift) }
      {
        start-block: stacks-block-height,
        last-payment: stacks-block-height,
        next-payment: (+ stacks-block-height (get duration plan)),
        active: true,
        auto-renew: false
      }
    )
    (map-set gifted-subscriptions
      { gift-id: gift-id }
      (merge gift { claimed: true })
    )
    (map-set gifter-stats
      { gifter: (get gifter gift) }
      (merge gifter-data { total-gifts-claimed: (+ (get total-gifts-claimed gifter-data) u1) })
    )
    (ok true)
  )
)

(define-public (revoke-gift (gift-id uint))
  (let
    (
      (gift (unwrap! (map-get? gifted-subscriptions { gift-id: gift-id }) ERR_NOT_FOUND))
      (plan (unwrap! (map-get? subscription-plans { plan-id: (get plan-id gift) }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get gifter gift)) ERR_UNAUTHORIZED)
    (asserts! (not (get claimed gift)) ERR_GIFT_ALREADY_CLAIMED)
    (asserts! (not (get revoked gift)) ERR_ALREADY_CANCELLED)
    (try! (as-contract (stx-transfer? (get price plan) tx-sender (get gifter gift))))
    (map-set gifted-subscriptions
      { gift-id: gift-id }
      (merge gift { revoked: true })
    )
    (ok true)
  )
)

(define-read-only (get-gift-details (gift-id uint))
  (map-get? gifted-subscriptions { gift-id: gift-id })
)

(define-read-only (get-gifter-statistics (gifter principal))
  (default-to { total-gifts-sent: u0, total-gifts-claimed: u0, total-amount-gifted: u0 }
    (map-get? gifter-stats { gifter: gifter }))
)

(define-read-only (has-pending-gift (recipient principal) (gift-id uint))
  (match (map-get? gifted-subscriptions { gift-id: gift-id })
    gift (and (is-eq (get recipient gift) recipient) (not (get claimed gift)) (not (get revoked gift)))
    false
  )
)