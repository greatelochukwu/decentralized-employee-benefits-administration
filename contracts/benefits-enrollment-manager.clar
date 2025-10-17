;; Benefits Enrollment Manager Contract
;; Manage employee benefits enrollment and plan selection, track eligibility changes,
;; coordinate open enrollment, handle plan modifications, and optimize benefits utilization

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_EMPLOYEE (err u101))
(define-constant ERR_INVALID_PLAN (err u102))
(define-constant ERR_ENROLLMENT_CLOSED (err u103))
(define-constant ERR_ALREADY_ENROLLED (err u104))
(define-constant ERR_INSUFFICIENT_BALANCE (err u105))
(define-constant ERR_EMPLOYEE_NOT_FOUND (err u106))
(define-constant ERR_PLAN_NOT_FOUND (err u107))

;; Data Variables
(define-data-var enrollment-period-active bool false)
(define-data-var total-employees uint u0)
(define-data-var total-plans uint u0)
(define-data-var contract-balance uint u0)

;; Employee Data Structure
(define-map employees
  { employee-id: uint }
  {
    name: (string-ascii 50),
    email: (string-ascii 100),
    department: (string-ascii 30),
    hire-date: uint,
    salary: uint,
    is-eligible: bool,
    enrollment-status: (string-ascii 20)
  }
)

;; Benefits Plan Data Structure
(define-map benefits-plans
  { plan-id: uint }
  {
    plan-name: (string-ascii 50),
    plan-type: (string-ascii 30),
    monthly-premium: uint,
    coverage-amount: uint,
    deductible: uint,
    is-active: bool,
    enrollment-limit: uint,
    current-enrollees: uint
  }
)

;; Employee Enrollment Data
(define-map employee-enrollments
  { employee-id: uint }
  {
    plan-id: uint,
    enrollment-date: uint,
    monthly-premium: uint,
    coverage-start-date: uint,
    coverage-end-date: uint,
    auto-renew: bool,
    beneficiaries: (list 5 (string-ascii 50))
  }
)

;; Plan Utilization Tracking
(define-map plan-utilization
  { plan-id: uint, month: uint }
  {
    total-claims: uint,
    total-amount: uint,
    active-members: uint,
    satisfaction-score: uint
  }
)

;; Admin Functions
(define-public (initialize-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set enrollment-period-active false)
    (ok true)
  )
)

(define-public (toggle-enrollment-period (active bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set enrollment-period-active active)
    (ok active)
  )
)

;; Employee Management Functions
(define-public (add-employee 
  (employee-id uint)
  (name (string-ascii 50))
  (email (string-ascii 100))
  (department (string-ascii 30))
  (hire-date uint)
  (salary uint)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? employees { employee-id: employee-id })) ERR_ALREADY_ENROLLED)
    
    (map-set employees
      { employee-id: employee-id }
      {
        name: name,
        email: email,
        department: department,
        hire-date: hire-date,
        salary: salary,
        is-eligible: true,
        enrollment-status: "eligible"
      }
    )
    
    (var-set total-employees (+ (var-get total-employees) u1))
    (ok employee-id)
  )
)

(define-public (update-employee-eligibility (employee-id uint) (eligible bool))
  (let ((employee-data (unwrap! (map-get? employees { employee-id: employee-id }) ERR_EMPLOYEE_NOT_FOUND)))
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set employees
      { employee-id: employee-id }
      (merge employee-data { is-eligible: eligible })
    )
    (ok eligible)
  )
)

;; Benefits Plan Management
(define-public (create-benefits-plan
  (plan-id uint)
  (plan-name (string-ascii 50))
  (plan-type (string-ascii 30))
  (monthly-premium uint)
  (coverage-amount uint)
  (deductible uint)
  (enrollment-limit uint)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? benefits-plans { plan-id: plan-id })) ERR_INVALID_PLAN)
    
    (map-set benefits-plans
      { plan-id: plan-id }
      {
        plan-name: plan-name,
        plan-type: plan-type,
        monthly-premium: monthly-premium,
        coverage-amount: coverage-amount,
        deductible: deductible,
        is-active: true,
        enrollment-limit: enrollment-limit,
        current-enrollees: u0
      }
    )
    
    (var-set total-plans (+ (var-get total-plans) u1))
    (ok plan-id)
  )
)

(define-public (deactivate-plan (plan-id uint))
  (let ((plan-data (unwrap! (map-get? benefits-plans { plan-id: plan-id }) ERR_PLAN_NOT_FOUND)))
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set benefits-plans
      { plan-id: plan-id }
      (merge plan-data { is-active: false })
    )
    (ok true)
  )
)

;; Employee Enrollment Functions
(define-public (enroll-employee
  (employee-id uint)
  (plan-id uint)
  (beneficiaries (list 5 (string-ascii 50)))
)
  (let (
    (employee-data (unwrap! (map-get? employees { employee-id: employee-id }) ERR_EMPLOYEE_NOT_FOUND))
    (plan-data (unwrap! (map-get? benefits-plans { plan-id: plan-id }) ERR_PLAN_NOT_FOUND))
    (current-block block-height)
  )
    (asserts! (var-get enrollment-period-active) ERR_ENROLLMENT_CLOSED)
    (asserts! (get is-eligible employee-data) ERR_INVALID_EMPLOYEE)
    (asserts! (get is-active plan-data) ERR_INVALID_PLAN)
    (asserts! (< (get current-enrollees plan-data) (get enrollment-limit plan-data)) ERR_ENROLLMENT_CLOSED)
    (asserts! (is-none (map-get? employee-enrollments { employee-id: employee-id })) ERR_ALREADY_ENROLLED)
    
    ;; Create enrollment record
    (map-set employee-enrollments
      { employee-id: employee-id }
      {
        plan-id: plan-id,
        enrollment-date: current-block,
        monthly-premium: (get monthly-premium plan-data),
        coverage-start-date: (+ current-block u144),
        coverage-end-date: (+ current-block u52560),
        auto-renew: true,
        beneficiaries: beneficiaries
      }
    )
    
    ;; Update employee status
    (map-set employees
      { employee-id: employee-id }
      (merge employee-data { enrollment-status: "enrolled" })
    )
    
    ;; Update plan enrollment count
    (map-set benefits-plans
      { plan-id: plan-id }
      (merge plan-data { current-enrollees: (+ (get current-enrollees plan-data) u1) })
    )
    
    (ok { employee-id: employee-id, plan-id: plan-id })
  )
)

(define-public (modify-enrollment
  (employee-id uint)
  (new-plan-id uint)
  (auto-renew bool)
)
  (let (
    (current-enrollment (unwrap! (map-get? employee-enrollments { employee-id: employee-id }) ERR_EMPLOYEE_NOT_FOUND))
    (new-plan (unwrap! (map-get? benefits-plans { plan-id: new-plan-id }) ERR_PLAN_NOT_FOUND))
    (old-plan (unwrap! (map-get? benefits-plans { plan-id: (get plan-id current-enrollment) }) ERR_PLAN_NOT_FOUND))
  )
    (asserts! (var-get enrollment-period-active) ERR_ENROLLMENT_CLOSED)
    (asserts! (get is-active new-plan) ERR_INVALID_PLAN)
    
    ;; Update old plan enrollment count
    (map-set benefits-plans
      { plan-id: (get plan-id current-enrollment) }
      (merge old-plan { current-enrollees: (- (get current-enrollees old-plan) u1) })
    )
    
    ;; Update new plan enrollment count
    (map-set benefits-plans
      { plan-id: new-plan-id }
      (merge new-plan { current-enrollees: (+ (get current-enrollees new-plan) u1) })
    )
    
    ;; Update enrollment record
    (map-set employee-enrollments
      { employee-id: employee-id }
      (merge current-enrollment {
        plan-id: new-plan-id,
        monthly-premium: (get monthly-premium new-plan),
        auto-renew: auto-renew
      })
    )
    
    (ok { employee-id: employee-id, new-plan-id: new-plan-id })
  )
)

;; Utilization Tracking
(define-public (update-plan-utilization
  (plan-id uint)
  (month uint)
  (claims uint)
  (amount uint)
  (satisfaction uint)
)
  (let ((plan-data (unwrap! (map-get? benefits-plans { plan-id: plan-id }) ERR_PLAN_NOT_FOUND)))
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set plan-utilization
      { plan-id: plan-id, month: month }
      {
        total-claims: claims,
        total-amount: amount,
        active-members: (get current-enrollees plan-data),
        satisfaction-score: satisfaction
      }
    )
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-employee-info (employee-id uint))
  (map-get? employees { employee-id: employee-id })
)

(define-read-only (get-employee-enrollment (employee-id uint))
  (map-get? employee-enrollments { employee-id: employee-id })
)

(define-read-only (get-benefits-plan (plan-id uint))
  (map-get? benefits-plans { plan-id: plan-id })
)

(define-read-only (get-plan-utilization (plan-id uint) (month uint))
  (map-get? plan-utilization { plan-id: plan-id, month: month })
)

(define-read-only (is-enrollment-active)
  (var-get enrollment-period-active)
)

(define-read-only (get-total-employees)
  (var-get total-employees)
)

(define-read-only (get-total-plans)
  (var-get total-plans)
)

(define-read-only (calculate-enrollment-rate (plan-id uint))
  (let ((plan-data (unwrap! (map-get? benefits-plans { plan-id: plan-id }) (err "Plan not found"))))
    (ok (/ (* (get current-enrollees plan-data) u100) (get enrollment-limit plan-data)))
  )
)
