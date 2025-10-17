;; Claims Processing Coordinator Contract
;; Coordinate benefits claims processing and provider payments, verify claim validity,
;; track claim status, manage appeals, and ensure timely claim resolution

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_INVALID_CLAIM (err u201))
(define-constant ERR_CLAIM_NOT_FOUND (err u202))
(define-constant ERR_CLAIM_ALREADY_PROCESSED (err u203))
(define-constant ERR_INSUFFICIENT_COVERAGE (err u204))
(define-constant ERR_INVALID_PROVIDER (err u205))
(define-constant ERR_APPEAL_DEADLINE_PASSED (err u206))
(define-constant ERR_INVALID_STATUS (err u207))
(define-constant ERR_PAYMENT_FAILED (err u208))

;; Claim Status Constants
(define-constant STATUS_PENDING "pending")
(define-constant STATUS_APPROVED "approved")
(define-constant STATUS_DENIED "denied")
(define-constant STATUS_PAID "paid")
(define-constant STATUS_APPEALED "appealed")

;; Data Variables
(define-data-var next-claim-id uint u1)
(define-data-var total-claims uint u0)
(define-data-var total-paid-amount uint u0)
(define-data-var processing-fee-rate uint u250) ;; 2.5% in basis points

;; Provider Data Structure
(define-map healthcare-providers
  { provider-id: uint }
  {
    name: (string-ascii 50),
    license-number: (string-ascii 30),
    specialty: (string-ascii 30),
    network-status: (string-ascii 20),
    payment-address: principal,
    is-active: bool,
    total-claims-processed: uint,
    average-processing-time: uint
  }
)

;; Claims Data Structure
(define-map insurance-claims
  { claim-id: uint }
  {
    employee-id: uint,
    provider-id: uint,
    claim-amount: uint,
    claim-type: (string-ascii 30),
    service-date: uint,
    submission-date: uint,
    status: (string-ascii 20),
    approved-amount: uint,
    denial-reason: (string-ascii 200),
    processing-date: uint,
    payment-date: uint,
    claim-description: (string-ascii 200)
  }
)

;; Appeals Data Structure
(define-map claim-appeals
  { appeal-id: uint }
  {
    claim-id: uint,
    employee-id: uint,
    appeal-date: uint,
    appeal-reason: (string-ascii 200),
    supporting-documents: (list 5 (string-ascii 100)),
    status: (string-ascii 20),
    review-date: uint,
    decision: (string-ascii 20),
    decision-reason: (string-ascii 200)
  }
)

;; Payment Tracking
(define-map provider-payments
  { payment-id: uint }
  {
    provider-id: uint,
    claim-id: uint,
    amount: uint,
    processing-fee: uint,
    payment-date: uint,
    transaction-hash: (string-ascii 64),
    status: (string-ascii 20)
  }
)

;; Claims Statistics
(define-map monthly-stats
  { year: uint, month: uint }
  {
    total-submitted: uint,
    total-approved: uint,
    total-denied: uint,
    total-paid: uint,
    average-processing-time: uint,
    fraud-detected: uint
  }
)

;; Provider Management
(define-public (register-provider
  (provider-id uint)
  (name (string-ascii 50))
  (license-number (string-ascii 30))
  (specialty (string-ascii 30))
  (payment-address principal)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? healthcare-providers { provider-id: provider-id })) ERR_INVALID_PROVIDER)
    
    (map-set healthcare-providers
      { provider-id: provider-id }
      {
        name: name,
        license-number: license-number,
        specialty: specialty,
        network-status: "in-network",
        payment-address: payment-address,
        is-active: true,
        total-claims-processed: u0,
        average-processing-time: u0
      }
    )
    (ok provider-id)
  )
)

(define-public (update-provider-status (provider-id uint) (active bool))
  (let ((provider-data (unwrap! (map-get? healthcare-providers { provider-id: provider-id }) ERR_INVALID_PROVIDER)))
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set healthcare-providers
      { provider-id: provider-id }
      (merge provider-data { is-active: active })
    )
    (ok active)
  )
)

;; Claims Submission
(define-public (submit-claim
  (employee-id uint)
  (provider-id uint)
  (claim-amount uint)
  (claim-type (string-ascii 30))
  (service-date uint)
  (description (string-ascii 200))
)
  (let ((claim-id (var-get next-claim-id)))
    (asserts! (> claim-amount u0) ERR_INVALID_CLAIM)
    (asserts! (is-some (map-get? healthcare-providers { provider-id: provider-id })) ERR_INVALID_PROVIDER)
    (asserts! (<= service-date block-height) ERR_INVALID_CLAIM)
    
    (map-set insurance-claims
      { claim-id: claim-id }
      {
        employee-id: employee-id,
        provider-id: provider-id,
        claim-amount: claim-amount,
        claim-type: claim-type,
        service-date: service-date,
        submission-date: block-height,
        status: STATUS_PENDING,
        approved-amount: u0,
        denial-reason: "",
        processing-date: u0,
        payment-date: u0,
        claim-description: description
      }
    )
    
    (var-set next-claim-id (+ claim-id u1))
    (var-set total-claims (+ (var-get total-claims) u1))
    (ok claim-id)
  )
)

;; Claims Processing
(define-public (process-claim (claim-id uint) (decision (string-ascii 20)) (approved-amount uint) (reason (string-ascii 100)))
  (let ((claim-data (unwrap! (map-get? insurance-claims { claim-id: claim-id }) ERR_CLAIM_NOT_FOUND)))
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status claim-data) STATUS_PENDING) ERR_CLAIM_ALREADY_PROCESSED)
    
    (if (is-eq decision STATUS_APPROVED)
      (begin
        (asserts! (<= approved-amount (get claim-amount claim-data)) ERR_INVALID_CLAIM)
        (map-set insurance-claims
          { claim-id: claim-id }
          (merge claim-data {
            status: STATUS_APPROVED,
            approved-amount: approved-amount,
            processing-date: block-height,
            denial-reason: ""
          })
        )
      )
      (begin
        (map-set insurance-claims
          { claim-id: claim-id }
          (merge claim-data {
            status: STATUS_DENIED,
            approved-amount: u0,
            processing-date: block-height,
            denial-reason: reason
          })
        )
      )
    )
    (ok { claim-id: claim-id, decision: decision, amount: approved-amount })
  )
)

;; Provider Payment Processing
(define-public (process-payment (claim-id uint))
  (let (
    (claim-data (unwrap! (map-get? insurance-claims { claim-id: claim-id }) ERR_CLAIM_NOT_FOUND))
    (provider-data (unwrap! (map-get? healthcare-providers { provider-id: (get provider-id claim-data) }) ERR_INVALID_PROVIDER))
    (payment-amount (get approved-amount claim-data))
    (processing-fee (/ (* payment-amount (var-get processing-fee-rate)) u10000))
    (net-payment (- payment-amount processing-fee))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status claim-data) STATUS_APPROVED) ERR_INVALID_STATUS)
    (asserts! (> (get approved-amount claim-data) u0) ERR_INVALID_CLAIM)
    
    ;; Update claim status to paid
    (map-set insurance-claims
      { claim-id: claim-id }
      (merge claim-data {
        status: STATUS_PAID,
        payment-date: block-height
      })
    )
    
    ;; Record payment
    (map-set provider-payments
      { payment-id: claim-id }
      {
        provider-id: (get provider-id claim-data),
        claim-id: claim-id,
        amount: payment-amount,
        processing-fee: processing-fee,
        payment-date: block-height,
        transaction-hash: "",
        status: "completed"
      }
    )
    
    ;; Update totals
    (var-set total-paid-amount (+ (var-get total-paid-amount) payment-amount))
    
    ;; Update provider stats
    (map-set healthcare-providers
      { provider-id: (get provider-id claim-data) }
      (merge provider-data {
        total-claims-processed: (+ (get total-claims-processed provider-data) u1)
      })
    )
    
    (ok { claim-id: claim-id, amount: net-payment, fee: processing-fee })
  )
)

;; Appeals Management
(define-public (submit-appeal
  (claim-id uint)
  (appeal-reason (string-ascii 200))
  (supporting-docs (list 5 (string-ascii 100)))
)
  (let (
    (claim-data (unwrap! (map-get? insurance-claims { claim-id: claim-id }) ERR_CLAIM_NOT_FOUND))
    (appeal-id claim-id)
  )
    (asserts! (is-eq (get status claim-data) STATUS_DENIED) ERR_INVALID_STATUS)
    (asserts! (< (- block-height (get processing-date claim-data)) u2016) ERR_APPEAL_DEADLINE_PASSED) ;; 14 days
    
    (map-set claim-appeals
      { appeal-id: appeal-id }
      {
        claim-id: claim-id,
        employee-id: (get employee-id claim-data),
        appeal-date: block-height,
        appeal-reason: appeal-reason,
        supporting-documents: supporting-docs,
        status: "under-review",
        review-date: u0,
        decision: "",
        decision-reason: ""
      }
    )
    
    ;; Update claim status
    (map-set insurance-claims
      { claim-id: claim-id }
      (merge claim-data { status: STATUS_APPEALED })
    )
    
    (ok appeal-id)
  )
)

(define-public (process-appeal (appeal-id uint) (decision (string-ascii 20)) (new-amount uint) (reason (string-ascii 200)))
  (let (
    (appeal-data (unwrap! (map-get? claim-appeals { appeal-id: appeal-id }) ERR_CLAIM_NOT_FOUND))
    (claim-data (unwrap! (map-get? insurance-claims { claim-id: (get claim-id appeal-data) }) ERR_CLAIM_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status appeal-data) "under-review") ERR_CLAIM_ALREADY_PROCESSED)
    
    ;; Update appeal record
    (map-set claim-appeals
      { appeal-id: appeal-id }
      (merge appeal-data {
        status: "completed",
        review-date: block-height,
        decision: decision,
        decision-reason: reason
      })
    )
    
    ;; Update claim based on appeal decision
    (if (is-eq decision "approved")
      (map-set insurance-claims
        { claim-id: (get claim-id appeal-data) }
        (merge claim-data {
          status: STATUS_APPROVED,
          approved-amount: new-amount,
          denial-reason: ""
        })
      )
        (map-set insurance-claims
          { claim-id: (get claim-id appeal-data) }
          (merge claim-data {
            status: STATUS_DENIED,
            denial-reason: reason
          })
      )
    )
    
    (ok { appeal-id: appeal-id, decision: decision })
  )
)

;; Statistics and Reporting
(define-public (update-monthly-stats
  (year uint) (month uint)
  (submitted uint) (approved uint) (denied uint) (paid uint)
  (avg-processing-time uint) (fraud-count uint)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set monthly-stats
      { year: year, month: month }
      {
        total-submitted: submitted,
        total-approved: approved,
        total-denied: denied,
        total-paid: paid,
        average-processing-time: avg-processing-time,
        fraud-detected: fraud-count
      }
    )
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-claim-details (claim-id uint))
  (map-get? insurance-claims { claim-id: claim-id })
)

(define-read-only (get-provider-info (provider-id uint))
  (map-get? healthcare-providers { provider-id: provider-id })
)

(define-read-only (get-appeal-details (appeal-id uint))
  (map-get? claim-appeals { appeal-id: appeal-id })
)

(define-read-only (get-payment-info (payment-id uint))
  (map-get? provider-payments { payment-id: payment-id })
)

(define-read-only (get-monthly-statistics (year uint) (month uint))
  (map-get? monthly-stats { year: year, month: month })
)

(define-read-only (get-total-claims)
  (var-get total-claims)
)

(define-read-only (get-total-paid)
  (var-get total-paid-amount)
)

(define-read-only (get-processing-fee-rate)
  (var-get processing-fee-rate)
)

(define-read-only (calculate-approval-rate (total-submitted uint) (total-approved uint))
  (if (is-eq total-submitted u0)
    u0
    (/ (* total-approved u100) total-submitted)
  )
)
