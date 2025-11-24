;; title: credit-core
;; version: 1.0.0
;; summary: Low-collateral micro-lending system with on-chain reputation scoring
;; description: Creates loan positions, handles repayment schedules, adjusts reputation scores, and triggers penalties

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-AMOUNT (err u101))
(define-constant ERR-INVALID-LOAN-TERM (err u102))
(define-constant ERR-INSUFFICIENT-COLLATERAL (err u103))
(define-constant ERR-LOAN-NOT-FOUND (err u104))
(define-constant ERR-LOAN-ALREADY-REPAID (err u105))
(define-constant ERR-LOAN-DEFAULTED (err u106))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u107))
(define-constant ERR-LOW-REPUTATION (err u108))
(define-constant ERR-TRANSFER-FAILED (err u109))

;; Loan parameters
(define-constant MIN-LOAN-AMOUNT u100000000) ;; 100 STX in micro-STX
(define-constant MAX-LOAN-AMOUNT u50000000000) ;; 50,000 STX
(define-constant MIN-COLLATERAL-PERCENT u10) ;; 10% minimum
(define-constant MAX-LOAN-TERM u365) ;; 365 days maximum
(define-constant INITIAL-REPUTATION u500) ;; Starting reputation score
(define-constant MAX-REPUTATION u1000)
(define-constant MIN-REPUTATION u0)
(define-constant REPUTATION-BOOST-PER-REPAYMENT u20)
(define-constant REPUTATION-PENALTY-LATE u50)
(define-constant REPUTATION-PENALTY-DEFAULT u200)

;; Data Variables
(define-data-var loan-nonce uint u0)
(define-data-var contract-paused bool false)

;; Data Maps
(define-map loans
  uint
  {
    borrower: principal,
    amount: uint,
    collateral: uint,
    interest-rate: uint,
    term-days: uint,
    amount-repaid: uint,
    created-at: uint,
    status: (string-ascii 20)
  }
)

(define-map user-reputation
  principal
  uint
)

(define-map user-active-loans
  principal
  (list 10 uint)
)

(define-map loan-repayment-schedule
  uint
  {
    total-due: uint,
    due-date: uint,
    last-payment-date: uint
  }
)

;; Private Functions

(define-private (calculate-interest (amount uint) (reputation uint))
  ;; Interest rate: 5-20% based on reputation (better reputation = lower rate)
  ;; High reputation (800-1000): 5%
  ;; Medium reputation (500-799): 10%
  ;; Low reputation (0-499): 20%
  (let
    (
      (rate (if (>= reputation u800)
                u5
                (if (>= reputation u500)
                    u10
                    u20)))
    )
    (/ (* amount rate) u100)
  )
)

(define-private (calculate-total-due (amount uint) (interest uint))
  (+ amount interest)
)


(define-private (add-to-user-loans (user principal) (loan-id uint))
  (let
    (
      (current-loans (default-to (list) (map-get? user-active-loans user)))
    )
    (map-set user-active-loans user (unwrap-panic (as-max-len? (append current-loans loan-id) u10)))
  )
)

(define-private (update-reputation (user principal) (delta int))
  (let
    (
      (current-rep (default-to INITIAL-REPUTATION (map-get? user-reputation user)))
      (new-rep (if (< delta 0)
                   (if (> current-rep (to-uint (- 0 delta)))
                       (- current-rep (to-uint (- 0 delta)))
                       MIN-REPUTATION)
                   (let ((sum (+ current-rep (to-uint delta))))
                     (if (> sum MAX-REPUTATION)
                         MAX-REPUTATION
                         sum))))
    )
    (map-set user-reputation user new-rep)
    (ok new-rep)
  )
)

;; Public Functions

(define-public (create-loan (amount uint) (term-days uint) (collateral uint))
  (let
    (
      (loan-id (+ (var-get loan-nonce) u1))
      (borrower tx-sender)
      (reputation (default-to INITIAL-REPUTATION (map-get? user-reputation borrower)))
      (min-collateral (/ (* amount MIN-COLLATERAL-PERCENT) u100))
      (interest (calculate-interest amount reputation))
      (total-due (calculate-total-due amount interest))
      (current-height stacks-block-height)
      (due-date (+ current-height (* term-days u144))) ;; Approx 144 blocks per day
    )
    ;; Validations
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= amount MIN-LOAN-AMOUNT) (<= amount MAX-LOAN-AMOUNT)) ERR-INVALID-AMOUNT)
    (asserts! (and (> term-days u0) (<= term-days MAX-LOAN-TERM)) ERR-INVALID-LOAN-TERM)
    (asserts! (>= collateral min-collateral) ERR-INSUFFICIENT-COLLATERAL)
    (asserts! (>= reputation u300) ERR-LOW-REPUTATION)

    ;; Transfer collateral to contract
    (try! (stx-transfer? collateral borrower (as-contract tx-sender)))

    ;; Transfer loan amount to borrower
    (try! (as-contract (stx-transfer? amount tx-sender borrower)))

    ;; Create loan record
    (map-set loans loan-id
      {
        borrower: borrower,
        amount: amount,
        collateral: collateral,
        interest-rate: (/ (* interest u100) amount),
        term-days: term-days,
        amount-repaid: u0,
        created-at: current-height,
        status: "active"
      }
    )

    ;; Set repayment schedule
    (map-set loan-repayment-schedule loan-id
      {
        total-due: total-due,
        due-date: due-date,
        last-payment-date: current-height
      }
    )

    ;; Update tracking
    (add-to-user-loans borrower loan-id)
    (var-set loan-nonce loan-id)

    (ok loan-id)
  )
)

(define-public (make-repayment (loan-id uint) (amount uint))
  (let
    (
      (loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
      (schedule (unwrap! (map-get? loan-repayment-schedule loan-id) ERR-LOAN-NOT-FOUND))
      (borrower (get borrower loan))
      (current-repaid (get amount-repaid loan))
      (total-due (get total-due schedule))
      (remaining (- total-due current-repaid))
      (new-repaid (+ current-repaid amount))
    )
    ;; Validations
    (asserts! (is-eq tx-sender borrower) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status loan) "active") ERR-LOAN-ALREADY-REPAID)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= amount remaining) ERR-INVALID-AMOUNT)

    ;; Transfer payment to contract
    (try! (stx-transfer? amount borrower (as-contract tx-sender)))

    ;; Update loan record and handle reputation
    (begin
      (if (>= new-repaid total-due)
          ;; Loan fully repaid
          (begin
            (map-set loans loan-id (merge loan { amount-repaid: new-repaid, status: "repaid" }))
            ;; Return collateral
            (unwrap! (as-contract (stx-transfer? (get collateral loan) tx-sender borrower)) ERR-TRANSFER-FAILED)
            ;; Boost reputation
            (unwrap! (update-reputation borrower (to-int REPUTATION-BOOST-PER-REPAYMENT)) ERR-TRANSFER-FAILED)
          )
          ;; Partial repayment
          (begin
            (map-set loans loan-id (merge loan { amount-repaid: new-repaid }))
            (map-set loan-repayment-schedule loan-id (merge schedule { last-payment-date: stacks-block-height }))
            u0
          )
      )
      (ok new-repaid)
    )
  )
)

(define-public (apply-penalty (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
      (schedule (unwrap! (map-get? loan-repayment-schedule loan-id) ERR-LOAN-NOT-FOUND))
      (borrower (get borrower loan))
      (due-date (get due-date schedule))
    )
    ;; Only contract owner or system can apply penalties
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status loan) "active") ERR-LOAN-ALREADY-REPAID)

    ;; Check if loan is overdue
    (if (> stacks-block-height due-date)
        (begin
          ;; Mark as defaulted
          (map-set loans loan-id (merge loan { status: "defaulted" }))
          ;; Apply heavy reputation penalty
          (unwrap! (update-reputation borrower (- 0 (to-int REPUTATION-PENALTY-DEFAULT))) ERR-TRANSFER-FAILED)
          (ok true)
        )
        (begin
          ;; Apply late payment penalty
          (unwrap! (update-reputation borrower (- 0 (to-int REPUTATION-PENALTY-LATE))) ERR-TRANSFER-FAILED)
          (ok false)
        )
    )
  )
)

(define-public (pause-contract (paused bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set contract-paused paused)
    (ok paused)
  )
)

;; Read-Only Functions

(define-read-only (get-loan (loan-id uint))
  (map-get? loans loan-id)
)

(define-read-only (get-loan-schedule (loan-id uint))
  (map-get? loan-repayment-schedule loan-id)
)

(define-read-only (get-reputation (user principal))
  (default-to INITIAL-REPUTATION (map-get? user-reputation user))
)

(define-read-only (get-user-loans (user principal))
  (default-to (list) (map-get? user-active-loans user))
)

(define-read-only (is-loan-overdue (loan-id uint))
  (match (map-get? loan-repayment-schedule loan-id)
    schedule (> stacks-block-height (get due-date schedule))
    false
  )
)

(define-read-only (get-remaining-balance (loan-id uint))
  (match (map-get? loans loan-id)
    loan
      (match (map-get? loan-repayment-schedule loan-id)
        schedule
          (let
            (
              (total-due (get total-due schedule))
              (repaid (get amount-repaid loan))
            )
            (ok (- total-due repaid))
          )
        ERR-LOAN-NOT-FOUND
      )
    ERR-LOAN-NOT-FOUND
  )
)

(define-read-only (get-contract-status)
  {
    total-loans: (var-get loan-nonce),
    paused: (var-get contract-paused)
  }
)

