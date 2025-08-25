;; Municipal Composting Management Contract
;; Handles composting program enrollment, bin distribution, and organic waste tracking

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-INVALID-PARTICIPANT (err u301))
(define-constant ERR-INVALID-BIN (err u302))
(define-constant ERR-PARTICIPANT-NOT-FOUND (err u303))
(define-constant ERR-BIN-NOT-FOUND (err u304))
(define-constant ERR-INVALID-QUANTITY (err u305))
(define-constant ERR-INVALID-QUALITY (err u306))
(define-constant ERR-ALREADY-ENROLLED (err u307))
(define-constant ERR-BIN-ALREADY-ASSIGNED (err u308))
(define-constant ERR-INVALID-COMPOST-TYPE (err u309))
(define-constant ERR-INSUFFICIENT-CONTRIBUTION (err u310))
(define-constant ERR-INVALID-DISTRIBUTION (err u311))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Compost type constants
(define-constant COMPOST-FOOD-SCRAPS u1)
(define-constant COMPOST-YARD-WASTE u2)
(define-constant COMPOST-PAPER-ORGANIC u3)
(define-constant COMPOST-MIXED-ORGANIC u4)

;; Bin size constants
(define-constant BIN-SIZE-SMALL u1)
(define-constant BIN-SIZE-MEDIUM u2)
(define-constant BIN-SIZE-LARGE u3)

;; Data variables
(define-data-var next-participant-id uint u1)
(define-data-var next-bin-id uint u1)
(define-data-var next-batch-id uint u1)
(define-data-var total-participants uint u0)
(define-data-var total-bins-distributed uint u0)
(define-data-var total-compost-produced uint u0)

;; Composting program participants
(define-map composting-participants
  { participant-id: uint }
  {
    household-address: (string-ascii 100),
    contact-principal: principal,
    enrollment-date: uint,
    bin-assigned: uint,
    participation-status: (string-ascii 20),
    total-contributions: uint,
    total-weight-kg: uint,
    quality-score: uint,
    compost-received: uint,
    reward-points: uint,
    last-contribution: uint
  }
)

;; Composting bins
(define-map composting-bins
  { bin-id: uint }
  {
    bin-type: (string-ascii 30),
    size-category: uint,
    capacity-kg: uint,
    assigned-participant: uint,
    distribution-date: uint,
    current-fill-level: uint,
    maintenance-status: (string-ascii 20),
    last-collection: uint,
    total-collections: uint,
    status: (string-ascii 20)
  }
)

;; Organic waste contributions
(define-map waste-contributions
  { participant-id: uint, contribution-id: uint }
  {
    compost-type: uint,
    weight-kg: uint,
    quality-rating: uint,
    contamination-level: uint,
    contribution-date: uint,
    collection-status: (string-ascii 20),
    verified-by: principal,
    processing-batch: uint,
    notes: (string-ascii 100)
  }
)

;; Compost production batches
(define-map compost-batches
  { batch-id: uint }
  {
    input-materials: (list 10 uint),
    total-input-weight: uint,
    participants-count: uint,
    processing-start: uint,
    processing-duration: uint,
    output-weight: uint,
    compost-quality: uint,
    processing-method: (string-ascii 50),
    distribution-ready: bool,
    batch-status: (string-ascii 20)
  }
)

;; Compost distribution records
(define-map compost-distributions
  { participant-id: uint, distribution-id: uint }
  {
    batch-id: uint,
    quantity-kg: uint,
    distribution-date: uint,
    quality-grade: (string-ascii 20),
    pickup-location: (string-ascii 100),
    pickup-status: (string-ascii 20),
    satisfaction-rating: uint
  }
)

;; Program performance metrics
(define-map program-performance
  { period: uint }
  {
    total-participants: uint,
    total-organic-waste: uint,
    total-compost-produced: uint,
    average-quality-score: uint,
    contamination-rate: uint,
    diversion-rate: uint,
    cost-per-kg: uint,
    participant-satisfaction: uint
  }
)

;; Educational resources
(define-map educational-resources
  { resource-id: uint }
  {
    title: (string-ascii 100),
    resource-type: (string-ascii 30),
    content-focus: (string-ascii 50),
    access-count: uint,
    effectiveness-score: uint,
    created-at: uint
  }
)

;; Access control
(define-map authorized-users
  { user: principal }
  { role: (string-ascii 20), active: bool }
)

;; Initialize contract owner as admin
(map-set authorized-users
  { user: CONTRACT-OWNER }
  { role: "admin", active: true }
)

;; Authorization check
(define-private (is-authorized (user principal) (required-role (string-ascii 20)))
  (match (map-get? authorized-users { user: user })
    user-data (and (get active user-data)
                   (or (is-eq (get role user-data) "admin")
                       (is-eq (get role user-data) required-role)))
    false
  )
)

;; Add authorized user
(define-public (add-authorized-user (user principal) (role (string-ascii 20)))
  (begin
    (asserts! (is-authorized tx-sender "admin") ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq role "admin") (is-eq role "manager") (is-eq role "collector")) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-users
      { user: user }
      { role: role, active: true }
    ))
  )
)

;; Enroll participant in composting program
(define-public (enroll-participant
  (household-address (string-ascii 100))
  (contact-principal principal)
  (requested-bin-size uint)
)
  (let ((participant-id (var-get next-participant-id)))
    (begin
      (asserts! (is-authorized tx-sender "manager") ERR-NOT-AUTHORIZED)
      (asserts! (< (len household-address) u101) ERR-INVALID-PARTICIPANT)
      (asserts! (and (>= requested-bin-size u1) (<= requested-bin-size u3)) ERR-INVALID-BIN)

      (map-set composting-participants
        { participant-id: participant-id }
        {
          household-address: household-address,
          contact-principal: contact-principal,
          enrollment-date: block-height,
          bin-assigned: u0,
          participation-status: "enrolled",
          total-contributions: u0,
          total-weight-kg: u0,
          quality-score: u10,
          compost-received: u0,
          reward-points: u0,
          last-contribution: u0
        }
      )

      (var-set next-participant-id (+ participant-id u1))
      (var-set total-participants (+ (var-get total-participants) u1))
      (ok participant-id)
    )
  )
)

;; Distribute composting bin
(define-public (distribute-bin
  (participant-id uint)
  (bin-type (string-ascii 30))
  (size-category uint)
  (capacity-kg uint)
)
  (let (
    (bin-id (var-get next-bin-id))
    (participant-data (unwrap! (map-get? composting-participants { participant-id: participant-id }) ERR-PARTICIPANT-NOT-FOUND))
  )
    (begin
      (asserts! (is-authorized tx-sender "manager") ERR-NOT-AUTHORIZED)
      (asserts! (is-eq (get bin-assigned participant-data) u0) ERR-BIN-ALREADY-ASSIGNED)
      (asserts! (< (len bin-type) u31) ERR-INVALID-BIN)
      (asserts! (and (>= size-category u1) (<= size-category u3)) ERR-INVALID-BIN)
      (asserts! (> capacity-kg u0) ERR-INVALID-QUANTITY)

      ;; Create bin record
      (map-set composting-bins
        { bin-id: bin-id }
        {
          bin-type: bin-type,
          size-category: size-category,
          capacity-kg: capacity-kg,
          assigned-participant: participant-id,
          distribution-date: block-height,
          current-fill-level: u0,
          maintenance-status: "good",
          last-collection: u0,
          total-collections: u0,
          status: "active"
        }
      )

      ;; Update participant with bin assignment
      (map-set composting-participants
        { participant-id: participant-id }
        (merge participant-data {
          bin-assigned: bin-id,
          participation-status: "active"
        })
      )

      (var-set next-bin-id (+ bin-id u1))
      (var-set total-bins-distributed (+ (var-get total-bins-distributed) u1))
      (ok bin-id)
    )
  )
)

;; Record organic waste contribution
(define-public (record-contribution
  (participant-id uint)
  (compost-type uint)
  (weight-kg uint)
  (quality-rating uint)
  (contamination-level uint)
  (notes (string-ascii 100))
)
  (let (
    (participant-data (unwrap! (map-get? composting-participants { participant-id: participant-id }) ERR-PARTICIPANT-NOT-FOUND))
    (contribution-id (+ (get total-contributions participant-data) u1))
    (bin-data (unwrap! (map-get? composting-bins { bin-id: (get bin-assigned participant-data) }) ERR-BIN-NOT-FOUND))
  )
    (begin
      (asserts! (is-authorized tx-sender "collector") ERR-NOT-AUTHORIZED)
      (asserts! (and (>= compost-type u1) (<= compost-type u4)) ERR-INVALID-COMPOST-TYPE)
      (asserts! (> weight-kg u0) ERR-INVALID-QUANTITY)
      (asserts! (and (>= quality-rating u1) (<= quality-rating u10)) ERR-INVALID-QUALITY)
      (asserts! (and (>= contamination-level u0) (<= contamination-level u10)) ERR-INVALID-QUALITY)
      (asserts! (< (len notes) u101) ERR-INVALID-PARTICIPANT)

      ;; Record contribution
      (map-set waste-contributions
        { participant-id: participant-id, contribution-id: contribution-id }
        {
          compost-type: compost-type,
          weight-kg: weight-kg,
          quality-rating: quality-rating,
          contamination-level: contamination-level,
          contribution-date: block-height,
          collection-status: "collected",
          verified-by: tx-sender,
          processing-batch: u0,
          notes: notes
        }
      )

      ;; Update participant data
      (map-set composting-participants
        { participant-id: participant-id }
        (merge participant-data {
          total-contributions: contribution-id,
          total-weight-kg: (+ (get total-weight-kg participant-data) weight-kg),
          quality-score: (update-quality-score (get quality-score participant-data) quality-rating),
          reward-points: (+ (get reward-points participant-data) (calculate-contribution-reward weight-kg quality-rating contamination-level)),
          last-contribution: block-height
        })
      )

      ;; Update bin status
      (map-set composting-bins
        { bin-id: (get bin-assigned participant-data) }
        (merge bin-data {
          current-fill-level: u0,
          last-collection: block-height,
          total-collections: (+ (get total-collections bin-data) u1)
        })
      )

      (ok contribution-id)
    )
  )
)

;; Calculate contribution reward
(define-private (calculate-contribution-reward (weight-kg uint) (quality-rating uint) (contamination-level uint))
  (let (
    (base-reward (* weight-kg u10))
    (quality-bonus (if (>= quality-rating u8) u50 u0))
    (contamination-penalty (if (> contamination-level u3) u25 u0))
  )
    (if (> (+ base-reward quality-bonus) contamination-penalty)
        (- (+ base-reward quality-bonus) contamination-penalty)
        u0)
  )
)

;; Update quality score
(define-private (update-quality-score (current-score uint) (new-rating uint))
  (/ (+ (* current-score u9) new-rating) u10)
)

;; Create compost production batch
(define-public (create-compost-batch
  (input-materials (list 10 uint))
  (total-input-weight uint)
  (participants-count uint)
  (processing-method (string-ascii 50))
  (estimated-duration uint)
)
  (let ((batch-id (var-get next-batch-id)))
    (begin
      (asserts! (is-authorized tx-sender "manager") ERR-NOT-AUTHORIZED)
      (asserts! (> total-input-weight u0) ERR-INVALID-QUANTITY)
      (asserts! (> participants-count u0) ERR-INVALID-PARTICIPANT)
      (asserts! (< (len processing-method) u51) ERR-INVALID-COMPOST-TYPE)
      (asserts! (> estimated-duration u0) ERR-INVALID-QUANTITY)

      (map-set compost-batches
        { batch-id: batch-id }
        {
          input-materials: input-materials,
          total-input-weight: total-input-weight,
          participants-count: participants-count,
          processing-start: block-height,
          processing-duration: estimated-duration,
          output-weight: u0,
          compost-quality: u0,
          processing-method: processing-method,
          distribution-ready: false,
          batch-status: "processing"
        }
      )

      (var-set next-batch-id (+ batch-id u1))
      (ok batch-id)
    )
  )
)

;; Complete compost batch processing
(define-public (complete-batch-processing
  (batch-id uint)
  (output-weight uint)
  (compost-quality uint)
)
  (let ((batch-data (unwrap! (map-get? compost-batches { batch-id: batch-id }) ERR-BIN-NOT-FOUND)))
    (begin
      (asserts! (is-authorized tx-sender "manager") ERR-NOT-AUTHORIZED)
      (asserts! (> output-weight u0) ERR-INVALID-QUANTITY)
      (asserts! (and (>= compost-quality u1) (<= compost-quality u10)) ERR-INVALID-QUALITY)
      (asserts! (is-eq (get batch-status batch-data) "processing") ERR-INVALID-COMPOST-TYPE)

      (map-set compost-batches
        { batch-id: batch-id }
        (merge batch-data {
          output-weight: output-weight,
          compost-quality: compost-quality,
          distribution-ready: true,
          batch-status: "completed"
        })
      )

      (var-set total-compost-produced (+ (var-get total-compost-produced) output-weight))
      (ok true)
    )
  )
)

;; Distribute finished compost
(define-public (distribute-compost
  (participant-id uint)
  (batch-id uint)
  (quantity-kg uint)
  (quality-grade (string-ascii 20))
  (pickup-location (string-ascii 100))
)
  (let (
    (participant-data (unwrap! (map-get? composting-participants { participant-id: participant-id }) ERR-PARTICIPANT-NOT-FOUND))
    (batch-data (unwrap! (map-get? compost-batches { batch-id: batch-id }) ERR-BIN-NOT-FOUND))
    (distribution-id (+ (get compost-received participant-data) u1))
  )
    (begin
      (asserts! (is-authorized tx-sender "manager") ERR-NOT-AUTHORIZED)
      (asserts! (> quantity-kg u0) ERR-INVALID-QUANTITY)
      (asserts! (< (len quality-grade) u21) ERR-INVALID-QUALITY)
      (asserts! (< (len pickup-location) u101) ERR-INVALID-DISTRIBUTION)
      (asserts! (get distribution-ready batch-data) ERR-INVALID-DISTRIBUTION)

      ;; Record distribution
      (map-set compost-distributions
        { participant-id: participant-id, distribution-id: distribution-id }
        {
          batch-id: batch-id,
          quantity-kg: quantity-kg,
          distribution-date: block-height,
          quality-grade: quality-grade,
          pickup-location: pickup-location,
          pickup-status: "ready",
          satisfaction-rating: u0
        }
      )

      ;; Update participant compost received
      (map-set composting-participants
        { participant-id: participant-id }
        (merge participant-data {
          compost-received: distribution-id
        })
      )

      (ok distribution-id)
    )
  )
)

;; Calculate program performance metrics
(define-public (calculate-program-metrics (period uint))
  (let (
    (total-participants-count (var-get total-participants))
    (total-organic-waste-collected (calculate-total-organic-waste period))
    (total-compost-output (var-get total-compost-produced))
    (avg-quality (calculate-average-quality period))
    (contamination-rate (calculate-contamination-rate period))
    (diversion-rate (calculate-diversion-rate period))
  )
    (begin
      (asserts! (is-authorized tx-sender "manager") ERR-NOT-AUTHORIZED)

      (map-set program-performance
        { period: period }
        {
          total-participants: total-participants-count,
          total-organic-waste: total-organic-waste-collected,
          total-compost-produced: total-compost-output,
          average-quality-score: avg-quality,
          contamination-rate: contamination-rate,
          diversion-rate: diversion-rate,
          cost-per-kg: u50, ;; Would be calculated from operational costs
          participant-satisfaction: u8 ;; Would be from surveys
        }
      )

      (ok true)
    )
  )
)

;; Helper functions for metrics calculation
(define-private (calculate-total-organic-waste (period uint))
  u5000 ;; Simplified - would aggregate actual contributions
)

(define-private (calculate-average-quality (period uint))
  u7 ;; Simplified - would calculate from actual quality scores
)

(define-private (calculate-contamination-rate (period uint))
  u12 ;; Simplified - would calculate actual contamination percentage
)

(define-private (calculate-diversion-rate (period uint))
  u65 ;; Simplified - would calculate waste diverted from landfill
)

;; Read-only functions
(define-read-only (get-participant (participant-id uint))
  (map-get? composting-participants { participant-id: participant-id })
)

(define-read-only (get-bin (bin-id uint))
  (map-get? composting-bins { bin-id: bin-id })
)

(define-read-only (get-contribution (participant-id uint) (contribution-id uint))
  (map-get? waste-contributions { participant-id: participant-id, contribution-id: contribution-id })
)

(define-read-only (get-compost-batch (batch-id uint))
  (map-get? compost-batches { batch-id: batch-id })
)

(define-read-only (get-distribution (participant-id uint) (distribution-id uint))
  (map-get? compost-distributions { participant-id: participant-id, distribution-id: distribution-id })
)

(define-read-only (get-program-performance (period uint))
  (map-get? program-performance { period: period })
)

(define-read-only (get-total-participants)
  (var-get total-participants)
)

(define-read-only (get-total-bins-distributed)
  (var-get total-bins-distributed)
)

(define-read-only (get-total-compost-produced)
  (var-get total-compost-produced)
)

;; Update bin maintenance status
(define-public (update-bin-maintenance (bin-id uint) (maintenance-status (string-ascii 20)))
  (let ((bin-data (unwrap! (map-get? composting-bins { bin-id: bin-id }) ERR-BIN-NOT-FOUND)))
    (begin
      (asserts! (is-authorized tx-sender "collector") ERR-NOT-AUTHORIZED)
      (asserts! (or (is-eq maintenance-status "good")
                    (is-eq maintenance-status "needs-repair")
                    (is-eq maintenance-status "damaged")) ERR-INVALID-BIN)

      (map-set composting-bins
        { bin-id: bin-id }
        (merge bin-data {
          maintenance-status: maintenance-status,
          status: (if (is-eq maintenance-status "damaged") "inactive" (get status bin-data))
        })
      )

      (ok true)
    )
  )
)

;; Record satisfaction rating for compost distribution
(define-public (record-satisfaction-rating
  (participant-id uint)
  (distribution-id uint)
  (satisfaction-rating uint)
)
  (let ((distribution-data (unwrap! (map-get? compost-distributions { participant-id: participant-id, distribution-id: distribution-id }) ERR-INVALID-DISTRIBUTION)))
    (begin
      (asserts! (is-authorized tx-sender "manager") ERR-NOT-AUTHORIZED)
      (asserts! (and (>= satisfaction-rating u1) (<= satisfaction-rating u10)) ERR-INVALID-QUALITY)

      (map-set compost-distributions
        { participant-id: participant-id, distribution-id: distribution-id }
        (merge distribution-data {
          satisfaction-rating: satisfaction-rating,
          pickup-status: "completed"
        })
      )

      (ok true)
    )
  )
)
