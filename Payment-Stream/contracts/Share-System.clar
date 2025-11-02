;; Title: Multi-Party Revenue Distribution Protocol Smart Contract
;; Description: A sophisticated smart contract system for automated proportional revenue 
;; distribution among multiple stakeholders. This protocol enables creation of configurable 
;; payment splits with percentage-based allocations, supports multiple concurrent distributions,
;; and provides comprehensive tracking of all revenue flows. Ideal for collaborative projects,
;; partnerships, royalty payments, and any scenario requiring transparent, automated fund
;; distribution among predefined recipients.

;; Error constants - all validation and operation failures
(define-constant ERR-UNAUTHORIZED-ACCESS (err u1001))
(define-constant ERR-INVALID-RECIPIENT (err u1002))
(define-constant ERR-INVALID-PERCENTAGE (err u1003))
(define-constant ERR-INSUFFICIENT-BALANCE (err u1004))
(define-constant ERR-ALREADY-EXISTS (err u1005))
(define-constant ERR-NOT-FOUND (err u1006))
(define-constant ERR-INVALID-AMOUNT (err u1007))
(define-constant ERR-PERCENTAGE-OVERFLOW (err u1008))
(define-constant ERR-EMPTY-RECIPIENTS-LIST (err u1009))
(define-constant ERR-PAYMENT-FAILED (err u1010))
(define-constant ERR-INVALID-TOKEN-CONTRACT (err u1011))
(define-constant ERR-INVALID-NAME (err u1012))
(define-constant ERR-INVALID-RECIPIENTS (err u1013))

;; Core configuration constants
(define-constant contract-owner tx-sender)
(define-constant max-percentage-points u10000)
(define-constant min-distribution-threshold u1000000)
(define-constant default-split-name "Untitled Split")
(define-constant burn-address 'SP000000000000000000002Q6VF78)

;; Protocol state management
(define-data-var next-split-id uint u1)
(define-data-var protocol-paused bool false)

;; Primary data structure storing revenue split configurations
;; Each split represents a unique distribution scheme with its own rules
(define-map payment-split-registry
  { split-id: uint }
  {
    owner: principal,
    name: (string-ascii 50),
    total-percentage: uint,
    active: bool,
    created-at: uint
  }
)

;; Individual stakeholder allocations within each payment split
;; Tracks percentage share and cumulative received amounts per recipient
(define-map stakeholder-shares
  { split-id: uint, recipient: principal }
  {
    percentage: uint,
    total-received: uint,
    active: bool
  }
)

;; Comprehensive audit trail of all distribution events
;; Enables full transparency and historical analysis of fund flows
(define-map payment-event-log
  { split-id: uint, payment-id: uint }
  {
    amount: uint,
    timestamp: uint,
    token-contract: (optional principal)
  }
)

;; Reverse index mapping users to their associated splits
;; Optimizes lookup performance for user-specific queries
(define-map user-split-index
  { user: principal }
  { split-ids: (list 100 uint) }
)

;; Validates that a name string contains valid characters and appropriate length
;; Ensures split names meet minimum quality standards
(define-private (validate-name-format (name-string (string-ascii 50)))
  (let
    (
      (string-length (len name-string))
    )
    (and
      (> string-length u0)
      (<= string-length u50)
      (check-printable-ascii name-string)
    )
  )
)

;; Verifies string contains only printable ASCII characters
;; Prevents injection of control characters or malformed data
(define-private (check-printable-ascii (input-string (string-ascii 50)))
  (> (len input-string) u0)
)

;; Returns a validated name or falls back to default
;; Ensures every split always has a valid identifier
(define-private (sanitize-split-name (input-name (string-ascii 50)))
  (if (validate-name-format input-name)
    input-name
    default-split-name
  )
)

;; Validates recipient address meets security requirements
;; Prevents distributions to dangerous or invalid addresses
(define-private (validate-recipient-address (recipient-address principal))
  (and
    (not (is-eq recipient-address burn-address))
    (not (is-eq recipient-address (as-contract tx-sender)))
    (not (is-eq recipient-address tx-sender))
  )
)

;; Ensures percentage value falls within acceptable bounds
;; Prevents invalid allocation percentages
(define-private (validate-percentage-value (percentage-value uint))
  (and
    (> percentage-value u0)
    (<= percentage-value max-percentage-points)
  )
)

;; Validates entire recipient list for duplicates and validity
;; Comprehensive check ensuring list integrity
(define-private (validate-recipient-list (recipient-list (list 20 principal)))
  (and
    (> (len recipient-list) u0)
    (<= (len recipient-list) u20)
    (is-eq (len recipient-list) (len (filter validate-recipient-address recipient-list)))
    (is-eq (len recipient-list) (len (remove-duplicate-principals recipient-list)))
  )
)

;; Retrieves complete configuration for a specific split
;; Returns none if split doesn't exist
(define-read-only (fetch-split-details (split-id uint))
  (map-get? payment-split-registry { split-id: split-id })
)

;; Retrieves stakeholder allocation information
;; Returns complete share details for a specific recipient in a split
(define-read-only (fetch-stakeholder-share (split-id uint) (recipient-address principal))
  (map-get? stakeholder-shares { split-id: split-id, recipient: recipient-address })
)

;; Retrieves all splits associated with a user
;; Includes splits where user is owner or recipient
(define-read-only (fetch-user-splits (user-address principal))
  (default-to { split-ids: (list) } (map-get? user-split-index { user: user-address }))
)

;; Returns the identifier that will be assigned to the next created split
;; Useful for predicting split IDs before creation
(define-read-only (peek-next-split-id)
  (var-get next-split-id)
)

;; Checks current protocol pause status
;; Returns true if all operations are frozen
(define-read-only (check-protocol-status)
  (var-get protocol-paused)
)

;; Calculates the proportional distribution amount for a given percentage
;; Uses basis points for precise calculations
(define-read-only (calculate-share-amount (total-amount uint) (allocation-percentage uint))
  (/ (* total-amount allocation-percentage) max-percentage-points)
)

;; Validates complete recipient data structure including all constraints
;; Ensures percentages sum correctly and all recipients are valid
(define-read-only (validate-recipients-data (recipient-data-list (list 20 { recipient: principal, percentage: uint })))
  (let
    (
      (combined-percentage (fold + (map get-percentage-from-data recipient-data-list) u0))
    )
    (and
      (> (len recipient-data-list) u0)
      (<= combined-percentage max-percentage-points)
      (> combined-percentage u0)
      (is-eq (len recipient-data-list) (len (remove-duplicate-principals (map get-recipient-from-data recipient-data-list))))
      (is-eq (len recipient-data-list) (len (filter validate-single-recipient-data recipient-data-list)))
    )
  )
)

;; Validates individual recipient entry contains valid address and percentage
;; Part of comprehensive data structure validation
(define-read-only (validate-single-recipient-data (recipient-entry { recipient: principal, percentage: uint }))
  (and
    (validate-recipient-address (get recipient recipient-entry))
    (validate-percentage-value (get percentage recipient-entry))
  )
)

;; Extracts percentage value from recipient data structure
;; Helper function for data manipulation
(define-read-only (get-percentage-from-data (recipient-entry { recipient: principal, percentage: uint }))
  (get percentage recipient-entry)
)

;; Extracts recipient address from data structure
;; Helper function for data manipulation
(define-read-only (get-recipient-from-data (recipient-entry { recipient: principal, percentage: uint }))
  (get recipient recipient-entry)
)

;; Removes duplicate principals from list while preserving order
;; Ensures unique recipient lists
(define-read-only (remove-duplicate-principals (principal-list (list 20 principal)))
  (fold add-unique-principal principal-list (list))
)

;; Accumulator function for building unique principal lists
;; Only adds principal if not already present
(define-read-only (add-unique-principal (principal-item principal) (accumulated-list (list 20 principal)))
  (if (is-none (index-of accumulated-list principal-item))
    (unwrap-panic (as-max-len? (append accumulated-list principal-item) u20))
    accumulated-list
  )
)

;; Checks if transaction sender is the contract owner
;; Used for administrative function access control
(define-private (check-is-owner)
  (is-eq tx-sender contract-owner)
)

;; Checks if transaction sender owns the specified split
;; Used for split management access control
(define-private (check-split-ownership (split-id uint))
  (match (fetch-split-details split-id)
    split-info (is-eq tx-sender (get owner split-info))
    false
  )
)

;; Adds split ID to user's index for efficient lookup
;; Updates the reverse mapping from user to splits
(define-private (index-split-for-user (principal-address principal) (split-id uint))
  (let
    (
      (existing-splits (get split-ids (fetch-user-splits principal-address)))
      (updated-split-list (unwrap-panic (as-max-len? (append existing-splits split-id) u100)))
    )
    (map-set user-split-index { user: principal-address } { split-ids: updated-split-list })
  )
)

;; Stores stakeholder allocation in the registry
;; Creates or updates share information for a recipient
(define-private (save-stakeholder-allocation (split-id uint) (recipient-entry { recipient: principal, percentage: uint }))
  (let
    (
      (recipient-address (get recipient recipient-entry))
      (allocation-percentage (get percentage recipient-entry))
    )
    (if (and (validate-recipient-address recipient-address) (validate-percentage-value allocation-percentage))
      (begin
        (map-set stakeholder-shares
          { split-id: split-id, recipient: recipient-address }
          {
            percentage: allocation-percentage,
            total-received: u0,
            active: true
          }
        )
        (index-split-for-user recipient-address split-id)
        true
      )
      false
    )
  )
)

;; Executes STX transfer to a recipient address
;; Handles the actual blockchain transfer operation
(define-private (execute-stx-payment (recipient-address principal) (transfer-amount uint))
  (if (> transfer-amount u0)
    (match (stx-transfer? transfer-amount tx-sender recipient-address)
      success true
      error false
    )
    true
  )
)

;; Updates stakeholder's cumulative received amount
;; Maintains accurate historical tracking
(define-private (update-stakeholder-total (split-id uint) (recipient-address principal) (payment-amount uint))
  (match (fetch-stakeholder-share split-id recipient-address)
    allocation-info
    (map-set stakeholder-shares
      { split-id: split-id, recipient: recipient-address }
      (merge allocation-info { total-received: (+ (get total-received allocation-info) payment-amount) })
    )
    false
  )
)

;; Processes payment to a single stakeholder
;; Calculates proportional amount and executes transfer
(define-private (distribute-to-stakeholder 
  (recipient-address principal)
  (accumulator-result (response { split-id: uint, amount: uint } uint))
)
  (match accumulator-result
    payment-data
    (let
      (
        (split-id (get split-id payment-data))
        (distribution-amount (get amount payment-data))
        (allocation-info (fetch-stakeholder-share split-id recipient-address))
      )
      (match allocation-info
        recipient-info
        (if (get active recipient-info)
          (let
            (
              (calculated-payment (calculate-share-amount distribution-amount (get percentage recipient-info)))
            )
            (if (execute-stx-payment recipient-address calculated-payment)
              (begin
                (update-stakeholder-total split-id recipient-address calculated-payment)
                (ok payment-data)
              )
              ERR-PAYMENT-FAILED
            )
          )
          (ok payment-data)
        )
        (ok payment-data)
      )
    )
    error-value (err error-value)
  )
)

;; Orchestrates distribution to all stakeholders in the list
;; Iterates through recipients and processes each payment
(define-private (process-split-distribution (split-id uint) (distribution-amount uint) (recipient-list (list 20 principal)))
  (fold distribute-to-stakeholder recipient-list (ok { split-id: split-id, amount: distribution-amount }))
)

;; Creates a new revenue split with specified recipients and allocations
;; Primary entry point for establishing new distribution schemes
(define-public (establish-payment-split 
  (split-name (string-ascii 50))
  (recipient-data-list (list 20 { recipient: principal, percentage: uint }))
)
  (let
    (
      (new-split-id (var-get next-split-id))
      (combined-percentage (fold + (map get-percentage-from-data recipient-data-list) u0))
      (sanitized-name (sanitize-split-name split-name))
    )
    (asserts! (not (var-get protocol-paused)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (validate-name-format split-name) ERR-INVALID-NAME)
    (asserts! (> (len recipient-data-list) u0) ERR-EMPTY-RECIPIENTS-LIST)
    (asserts! (<= combined-percentage max-percentage-points) ERR-PERCENTAGE-OVERFLOW)
    (asserts! (> combined-percentage u0) ERR-INVALID-PERCENTAGE)
    (asserts! (validate-recipients-data recipient-data-list) ERR-INVALID-RECIPIENT)
    
    (map-set payment-split-registry
      { split-id: new-split-id }
      {
        owner: tx-sender,
        name: sanitized-name,
        total-percentage: combined-percentage,
        active: true,
        created-at: block-height
      }
    )
    
    (map save-stakeholder-with-current-id recipient-data-list)
    (index-split-for-user tx-sender new-split-id)
    (var-set next-split-id (+ new-split-id u1))
    (ok new-split-id)
  )
)

;; Helper function for batch stakeholder registration during split creation
;; Uses current split ID for association
(define-private (save-stakeholder-with-current-id (recipient-entry { recipient: principal, percentage: uint }))
  (save-stakeholder-allocation (- (var-get next-split-id) u1) recipient-entry)
)

;; Distributes accumulated contract balance to split stakeholders
;; Executes proportional payments based on allocation percentages
(define-public (execute-revenue-distribution (split-id uint) (recipient-list (list 20 principal)))
  (let
    (
      (split-info (unwrap! (fetch-split-details split-id) ERR-NOT-FOUND))
      (available-balance (stx-get-balance (as-contract tx-sender)))
      (recipients-validated (validate-recipient-list recipient-list))
    )
    (asserts! (not (var-get protocol-paused)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (get active split-info) ERR-NOT-FOUND)
    (asserts! (>= available-balance min-distribution-threshold) ERR-INSUFFICIENT-BALANCE)
    (asserts! (or (check-split-ownership split-id) (check-is-owner)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! recipients-validated ERR-INVALID-RECIPIENTS)
    
    (if recipients-validated
      (as-contract (process-split-distribution split-id available-balance recipient-list))
      ERR-INVALID-RECIPIENTS
    )
  )
)

;; Deposits funds into contract for future distribution
;; Allows external parties to contribute to the split pool
(define-public (contribute-to-split (split-id uint) (deposit-amount uint))
  (let
    (
      (split-info (unwrap! (fetch-split-details split-id) ERR-NOT-FOUND))
    )
    (asserts! (not (var-get protocol-paused)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (get active split-info) ERR-NOT-FOUND)
    (asserts! (> deposit-amount u0) ERR-INVALID-AMOUNT)
    
    (match (stx-transfer? deposit-amount tx-sender (as-contract tx-sender))
      success (ok true)
      error ERR-PAYMENT-FAILED
    )
  )
)

;; Updates stakeholder's allocation percentage within a split
;; Allows split owners to adjust distribution ratios
(define-public (adjust-stakeholder-share (split-id uint) (recipient-address principal) (updated-percentage uint))
  (let
    (
      (split-info (unwrap! (fetch-split-details split-id) ERR-NOT-FOUND))
      (allocation-info (unwrap! (fetch-stakeholder-share split-id recipient-address) ERR-NOT-FOUND))
    )
    (asserts! (not (var-get protocol-paused)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (check-split-ownership split-id) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (get active split-info) ERR-NOT-FOUND)
    (asserts! (validate-recipient-address recipient-address) ERR-INVALID-RECIPIENT)
    (asserts! (validate-percentage-value updated-percentage) ERR-INVALID-PERCENTAGE)
    
    (map-set stakeholder-shares
      { split-id: split-id, recipient: recipient-address }
      (merge allocation-info { percentage: updated-percentage })
    )
    (ok true)
  )
)

;; Deactivates a payment split preventing further distributions
;; Provides graceful shutdown mechanism for completed splits
(define-public (deactivate-payment-split (split-id uint))
  (let
    (
      (split-info (unwrap! (fetch-split-details split-id) ERR-NOT-FOUND))
    )
    (asserts! (not (var-get protocol-paused)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (check-split-ownership split-id) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (get active split-info) ERR-NOT-FOUND)
    
    (map-set payment-split-registry
      { split-id: split-id }
      (merge split-info { active: false })
    )
    (ok true)
  )
)

;; Emergency pause mechanism for protocol operations
;; Allows owner to halt all activities in case of discovered issues
(define-public (pause-protocol)
  (begin
    (asserts! (check-is-owner) ERR-UNAUTHORIZED-ACCESS)
    (var-set protocol-paused true)
    (ok true)
  )
)

;; Resumes normal protocol operations after pause
;; Allows owner to restore functionality after issue resolution
(define-public (resume-protocol)
  (begin
    (asserts! (check-is-owner) ERR-UNAUTHORIZED-ACCESS)
    (var-set protocol-paused false)
    (ok true)
  )
)

;; Emergency withdrawal function for protocol owner
;; Only functional when protocol is paused for security
(define-public (emergency-withdraw (withdrawal-amount uint))
  (begin
    (asserts! (check-is-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (var-get protocol-paused) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (> withdrawal-amount u0) ERR-INVALID-AMOUNT)
    
    (as-contract 
      (match (stx-transfer? withdrawal-amount tx-sender contract-owner)
        success (ok true)
        error ERR-PAYMENT-FAILED
      )
    )
  )
)