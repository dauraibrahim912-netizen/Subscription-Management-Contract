(define-constant CONTRACT_OWNER tx-sender)

(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_INSUFFICIENT_BALANCE (err u104))
(define-constant ERR_SUBSCRIPTION_EXPIRED (err u105))
(define-constant ERR_ALREADY_CANCELLED (err u106))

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