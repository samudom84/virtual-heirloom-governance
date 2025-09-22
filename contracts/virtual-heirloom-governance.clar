;; Virtual Heirloom Governance Framework

;; Supports multi-dimensional classification and granular access management for virtual artifacts

;; -----------------------------
;; CORE PROTOCOL CONSTANTS
;; -----------------------------
(define-constant PROTOCOL-OWNER tx-sender)

;; System response codes for various operational states
(define-constant ERROR-ASSET-NOT-FOUND (err u301))
(define-constant ERROR-UNAUTHORIZED-ACCESS (err u307))
(define-constant ERROR-DUPLICATE-REGISTRATION (err u302))
(define-constant ERROR-TITLE-FORMAT-VIOLATION (err u303))
(define-constant ERROR-MEASUREMENT-OUT-OF-BOUNDS (err u304))
(define-constant ERROR-PERMISSION-DENIED (err u305))
(define-constant ERROR-INVALID-RECIPIENT (err u306))
(define-constant ERROR-VIEW-ACCESS-RESTRICTED (err u308))

;; -----------------------------
;; PROTOCOL STATE VARIABLES
;; -----------------------------
(define-data-var total-vault-entries uint u0)

;; Core asset storage mapping with comprehensive metadata
(define-map quantum-vault-storage
  { asset-key: uint }
  {
    title-designation: (string-ascii 64),
    original-creator: principal,
    measurement-value: uint,
    creation-timestamp: uint,
    descriptive-content: (string-ascii 128),
    classification-tags: (list 10 (string-ascii 32))
  }
)

;; Access control matrix for individual vault entries
(define-map vault-access-control
  { asset-key: uint, authorized-user: principal }
  { viewing-enabled: bool }
)

;; -----------------------------
;; INTERNAL VALIDATION UTILITIES
;; -----------------------------

;; Confirms presence of asset in quantum vault storage
(define-private (vault-contains-asset? (asset-key uint))
  (is-some (map-get? quantum-vault-storage { asset-key: asset-key }))
)

;; Validates creator ownership of specified vault entry
(define-private (validate-creator-authority? (asset-key uint) (creator-principal principal))
  (match (map-get? quantum-vault-storage { asset-key: asset-key })
    vault-entry (is-eq (get original-creator vault-entry) creator-principal)
    false
  )
)

;; Extracts measurement data from vault entry
(define-private (extract-measurement-data (asset-key uint))
  (default-to u0 
    (get measurement-value 
      (map-get? quantum-vault-storage { asset-key: asset-key })
    )
  )
)

;; Validates individual classification tag format
(define-private (validate-tag-format? (tag (string-ascii 32)))
  (and 
    (> (len tag) u0)
    (< (len tag) u33)
  )
)

;; Performs comprehensive validation on classification tag collection
(define-private (validate-tag-collection? (tag-list (list 10 (string-ascii 32))))
  (and
    (> (len tag-list) u0)
    (<= (len tag-list) u10)
    (is-eq (len (filter validate-tag-format? tag-list)) (len tag-list))
  )
)

;; Generic string boundary validation utility
(define-private (check-string-boundaries (input-string (string-ascii 64)) (minimum-length uint) (maximum-length uint))
  (and 
    (>= (len input-string) minimum-length)
    (<= (len input-string) maximum-length)
  )
)

;; Atomic counter increment operation with previous value return
(define-private (advance-entry-counter)
  (let ((previous-count (var-get total-vault-entries)))
    (var-set total-vault-entries (+ previous-count u1))
    (ok previous-count)
  )
)

;; -----------------------------
;; PUBLIC PROTOCOL INTERFACE
;; -----------------------------

;; Primary asset registration endpoint with full metadata capture
(define-public (create-vault-entry (title-designation (string-ascii 64)) (measurement-value uint) (descriptive-content (string-ascii 128)) (classification-tags (list 10 (string-ascii 32))))
  (let
    (
      (next-asset-key (+ (var-get total-vault-entries) u1))
    )
    ;; Comprehensive input validation pipeline
    (asserts! (and (> (len title-designation) u0) (< (len title-designation) u65)) ERROR-TITLE-FORMAT-VIOLATION)
    (asserts! (and (> measurement-value u0) (< measurement-value u1000000000)) ERROR-MEASUREMENT-OUT-OF-BOUNDS)
    (asserts! (and (> (len descriptive-content) u0) (< (len descriptive-content) u129)) ERROR-TITLE-FORMAT-VIOLATION)
    (asserts! (validate-tag-collection? classification-tags) ERROR-TITLE-FORMAT-VIOLATION)

    ;; Create new vault entry with complete metadata
    (map-insert quantum-vault-storage
      { asset-key: next-asset-key }
      {
        title-designation: title-designation,
        original-creator: tx-sender,
        measurement-value: measurement-value,
        creation-timestamp: block-height,
        descriptive-content: descriptive-content,
        classification-tags: classification-tags
      }
    )

    ;; Grant default access permissions to creator
    (map-insert vault-access-control
      { asset-key: next-asset-key, authorized-user: tx-sender }
      { viewing-enabled: true }
    )

    ;; Update global entry counter
    (var-set total-vault-entries next-asset-key)
    (ok next-asset-key)
  )
)

;; Descriptive content retrieval interface
(define-public (retrieve-asset-description (asset-key uint))
  (let
    (
      (vault-entry (unwrap! (map-get? quantum-vault-storage { asset-key: asset-key }) ERROR-ASSET-NOT-FOUND))
    )
    (ok (get descriptive-content vault-entry))
  )
)

;; Access permission verification endpoint
(define-public (check-user-permissions (asset-key uint) (authorized-user principal))
  (let
    (
      (access-record (map-get? vault-access-control { asset-key: asset-key, authorized-user: authorized-user }))
    )
    (ok (is-some access-record))
  )
)

;; Classification tag enumeration service
(define-public (enumerate-asset-tags (asset-key uint))
  (let
    (
      (vault-entry (unwrap! (map-get? quantum-vault-storage { asset-key: asset-key }) ERROR-ASSET-NOT-FOUND))
    )
    (ok (len (get classification-tags vault-entry)))
  )
)

;; Title format compliance verification
(define-public (verify-title-compliance (title-designation (string-ascii 64)))
  (ok (and (> (len title-designation) u0) (<= (len title-designation) u64)))
)

;; Ownership transfer protocol with validation
(define-public (execute-ownership-transfer (asset-key uint) (new-creator principal))
  (let
    (
      (vault-entry (unwrap! (map-get? quantum-vault-storage { asset-key: asset-key }) ERROR-ASSET-NOT-FOUND))
    )
    (asserts! (vault-contains-asset? asset-key) ERROR-ASSET-NOT-FOUND)
    (asserts! (is-eq (get original-creator vault-entry) tx-sender) ERROR-PERMISSION-DENIED)

    ;; Execute ownership modification
    (map-set quantum-vault-storage
      { asset-key: asset-key }
      (merge vault-entry { original-creator: new-creator })
    )
    (ok true)
  )
)

;; Comprehensive metadata modification interface
(define-public (update-vault-metadata (asset-key uint) (updated-title (string-ascii 64)) (updated-measurement uint) (updated-description (string-ascii 128)) (updated-tags (list 10 (string-ascii 32))))
  (let
    (
      (vault-entry (unwrap! (map-get? quantum-vault-storage { asset-key: asset-key }) ERROR-ASSET-NOT-FOUND))
    )
    ;; Multi-stage validation process
    (asserts! (vault-contains-asset? asset-key) ERROR-ASSET-NOT-FOUND)
    (asserts! (is-eq (get original-creator vault-entry) tx-sender) ERROR-PERMISSION-DENIED)
    (asserts! (and (> (len updated-title) u0) (< (len updated-title) u65)) ERROR-TITLE-FORMAT-VIOLATION)
    (asserts! (and (> updated-measurement u0) (< updated-measurement u1000000000)) ERROR-MEASUREMENT-OUT-OF-BOUNDS)
    (asserts! (and (> (len updated-description) u0) (< (len updated-description) u129)) ERROR-TITLE-FORMAT-VIOLATION)
    (asserts! (validate-tag-collection? updated-tags) ERROR-TITLE-FORMAT-VIOLATION)

    ;; Apply comprehensive metadata updates
    (map-set quantum-vault-storage
      { asset-key: asset-key }
      (merge vault-entry { 
        title-designation: updated-title, 
        measurement-value: updated-measurement, 
        descriptive-content: updated-description, 
        classification-tags: updated-tags 
      })
    )
    (ok true)
  )
)

;; Permanent asset removal protocol
(define-public (purge-vault-entry (asset-key uint))
  (let
    (
      (vault-entry (unwrap! (map-get? quantum-vault-storage { asset-key: asset-key }) ERROR-ASSET-NOT-FOUND))
    )
    (asserts! (vault-contains-asset? asset-key) ERROR-ASSET-NOT-FOUND)
    (asserts! (is-eq (get original-creator vault-entry) tx-sender) ERROR-PERMISSION-DENIED)

    ;; Execute complete entry removal
    (map-delete quantum-vault-storage { asset-key: asset-key })
    (ok true)
  )
)

