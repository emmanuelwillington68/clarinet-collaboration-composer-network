;; Collaboration Tools and Workshopping Contract
;; Provides shared workspace, video consultations, sight-reading services,
;; chamber collaborations, and performance database for composer-performer partnerships

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-invalid-data (err u203))
(define-constant err-already-exists (err u204))
(define-constant err-invalid-status (err u205))
(define-constant err-not-participant (err u206))
(define-constant err-invalid-role (err u207))

;; Workspace and file status types
(define-constant file-status-draft u1)
(define-constant file-status-review u2)
(define-constant file-status-approved u3)
(define-constant file-status-final u4)

;; Consultation status types
(define-constant consultation-scheduled u1)
(define-constant consultation-completed u2)
(define-constant consultation-cancelled u3)

;; Collaboration status
(define-constant collaboration-active u1)
(define-constant collaboration-completed u2)
(define-constant collaboration-archived u3)

;; Data Variables
(define-data-var workspace-nonce uint u0)
(define-data-var file-nonce uint u0)
(define-data-var consultation-nonce uint u0)
(define-data-var recording-nonce uint u0)
(define-data-var chamber-project-nonce uint u0)
(define-data-var performance-nonce uint u0)

;; Shared workspace for composer-performer collaboration
(define-map workspaces
  { workspace-id: uint }
  {
    composer: principal,
    performer: principal,
    project-title: (string-utf8 100),
    project-description: (string-utf8 500),
    created-at: uint,
    status: uint,
    commission-reference: (optional uint)
  }
)

;; Files shared within workspace (score drafts, audio demos)
(define-map workspace-files
  { file-id: uint }
  {
    workspace-id: uint,
    uploader: principal,
    file-name: (string-ascii 100),
    file-type: (string-ascii 20),
    file-uri: (string-ascii 200),
    version: uint,
    status: uint,
    notes: (string-utf8 300),
    uploaded-at: uint
  }
)

;; Comments and feedback on files
(define-map file-comments
  { file-id: uint, comment-id: uint }
  {
    commenter: principal,
    comment-text: (string-utf8 500),
    timestamp: uint,
    in-reply-to: (optional uint)
  }
)

;; Video consultation scheduling
(define-map consultations
  { consultation-id: uint }
  {
    workspace-id: uint,
    composer: principal,
    performer: principal,
    scheduled-time: uint,
    duration-minutes: uint,
    agenda: (string-utf8 300),
    meeting-link: (string-ascii 200),
    status: uint,
    notes: (optional (string-utf8 500)),
    created-at: uint
  }
)

;; Sight-reading recordings and early draft feedback
(define-map sight-reading-recordings
  { recording-id: uint }
  {
    workspace-id: uint,
    performer: principal,
    file-reference: uint,
    recording-uri: (string-ascii 200),
    technical-notes: (string-utf8 300),
    suggestions: (string-utf8 500),
    difficulty-rating: uint,
    recorded-at: uint
  }
)

;; Chamber collaboration projects (multi-performer)
(define-map chamber-projects
  { project-id: uint }
  {
    composer: principal,
    lead-clarinetist: principal,
    project-title: (string-utf8 100),
    instrumentation: (string-ascii 200),
    performer-count: uint,
    description: (string-utf8 500),
    status: uint,
    created-at: uint
  }
)

;; Participants in chamber projects
(define-map chamber-participants
  { project-id: uint, participant: principal }
  {
    instrument: (string-ascii 50),
    role: (string-ascii 50),
    joined-at: uint,
    confirmed: bool
  }
)

;; Performance and premiere database
(define-map performances
  { performance-id: uint }
  {
    work-title: (string-utf8 100),
    composer: principal,
    performers: (list 10 principal),
    venue: (string-utf8 100),
    performance-date: uint,
    is-premiere: bool,
    recording-uri: (optional (string-ascii 200)),
    program-notes: (string-utf8 500),
    workspace-reference: (optional uint),
    created-at: uint
  }
)

;; Performance reviews and audience feedback
(define-map performance-reviews
  { performance-id: uint, reviewer: principal }
  {
    review-text: (string-utf8 500),
    rating: uint,
    would-recommend: bool,
    created-at: uint
  }
)

;; Read-only functions

(define-read-only (get-workspace (workspace-id uint))
  (map-get? workspaces { workspace-id: workspace-id })
)

(define-read-only (get-file (file-id uint))
  (map-get? workspace-files { file-id: file-id })
)

(define-read-only (get-consultation (consultation-id uint))
  (map-get? consultations { consultation-id: consultation-id })
)

(define-read-only (get-recording (recording-id uint))
  (map-get? sight-reading-recordings { recording-id: recording-id })
)

(define-read-only (get-chamber-project (project-id uint))
  (map-get? chamber-projects { project-id: project-id })
)

(define-read-only (get-chamber-participant (project-id uint) (participant principal))
  (map-get? chamber-participants { project-id: project-id, participant: participant })
)

(define-read-only (get-performance (performance-id uint))
  (map-get? performances { performance-id: performance-id })
)

(define-read-only (is-workspace-participant (workspace-id uint) (user principal))
  (match (map-get? workspaces { workspace-id: workspace-id })
    workspace (or (is-eq user (get composer workspace)) (is-eq user (get performer workspace)))
    false
  )
)

;; Public functions

;; Create a new collaborative workspace
(define-public (create-workspace
    (performer principal)
    (project-title (string-utf8 100))
    (project-description (string-utf8 500))
    (commission-reference (optional uint)))
  (let
    ((workspace-id (+ (var-get workspace-nonce) u1))
     (composer tx-sender))
    (map-set workspaces
      { workspace-id: workspace-id }
      {
        composer: composer,
        performer: performer,
        project-title: project-title,
        project-description: project-description,
        created-at: burn-block-height,
        status: collaboration-active,
        commission-reference: commission-reference
      }
    )
    (var-set workspace-nonce workspace-id)
    (ok workspace-id)
  )
)

;; Upload file to workspace (score draft, audio demo)
(define-public (upload-file
    (workspace-id uint)
    (file-name (string-ascii 100))
    (file-type (string-ascii 20))
    (file-uri (string-ascii 200))
    (version uint)
    (notes (string-utf8 300)))
  (let
    ((workspace (unwrap! (map-get? workspaces { workspace-id: workspace-id }) err-not-found))
     (file-id (+ (var-get file-nonce) u1)))
    (asserts! (is-workspace-participant workspace-id tx-sender) err-not-participant)
    (map-set workspace-files
      { file-id: file-id }
      {
        workspace-id: workspace-id,
        uploader: tx-sender,
        file-name: file-name,
        file-type: file-type,
        file-uri: file-uri,
        version: version,
        status: file-status-draft,
        notes: notes,
        uploaded-at: burn-block-height
      }
    )
    (var-set file-nonce file-id)
    (ok file-id)
  )
)

;; Update file status (draft -> review -> approved -> final)
(define-public (update-file-status (file-id uint) (new-status uint))
  (let
    ((file (unwrap! (map-get? workspace-files { file-id: file-id }) err-not-found))
     (workspace-id (get workspace-id file)))
    (asserts! (is-workspace-participant workspace-id tx-sender) err-not-participant)
    (asserts! (<= new-status file-status-final) err-invalid-status)
    (ok (map-set workspace-files
      { file-id: file-id }
      (merge file { status: new-status })
    ))
  )
)

;; Add comment to a file
(define-public (add-file-comment
    (file-id uint)
    (comment-id uint)
    (comment-text (string-utf8 500))
    (in-reply-to (optional uint)))
  (let
    ((file (unwrap! (map-get? workspace-files { file-id: file-id }) err-not-found))
     (workspace-id (get workspace-id file)))
    (asserts! (is-workspace-participant workspace-id tx-sender) err-not-participant)
    (ok (map-set file-comments
      { file-id: file-id, comment-id: comment-id }
      {
        commenter: tx-sender,
        comment-text: comment-text,
        timestamp: burn-block-height,
        in-reply-to: in-reply-to
      }
    ))
  )
)

;; Schedule video consultation
(define-public (schedule-consultation
    (workspace-id uint)
    (scheduled-time uint)
    (duration-minutes uint)
    (agenda (string-utf8 300))
    (meeting-link (string-ascii 200)))
  (let
    ((workspace (unwrap! (map-get? workspaces { workspace-id: workspace-id }) err-not-found))
     (consultation-id (+ (var-get consultation-nonce) u1)))
    (asserts! (is-workspace-participant workspace-id tx-sender) err-not-participant)
    (asserts! (> duration-minutes u0) err-invalid-data)
    (map-set consultations
      { consultation-id: consultation-id }
      {
        workspace-id: workspace-id,
        composer: (get composer workspace),
        performer: (get performer workspace),
        scheduled-time: scheduled-time,
        duration-minutes: duration-minutes,
        agenda: agenda,
        meeting-link: meeting-link,
        status: consultation-scheduled,
        notes: none,
        created-at: burn-block-height
      }
    )
    (var-set consultation-nonce consultation-id)
    (ok consultation-id)
  )
)

;; Complete consultation with notes
(define-public (complete-consultation
    (consultation-id uint)
    (notes (string-utf8 500)))
  (let
    ((consultation (unwrap! (map-get? consultations { consultation-id: consultation-id }) err-not-found))
     (workspace-id (get workspace-id consultation)))
    (asserts! (is-workspace-participant workspace-id tx-sender) err-not-participant)
    (asserts! (is-eq (get status consultation) consultation-scheduled) err-invalid-status)
    (ok (map-set consultations
      { consultation-id: consultation-id }
      (merge consultation { status: consultation-completed, notes: (some notes) })
    ))
  )
)

;; Submit sight-reading recording with feedback
(define-public (submit-sight-reading
    (workspace-id uint)
    (file-reference uint)
    (recording-uri (string-ascii 200))
    (technical-notes (string-utf8 300))
    (suggestions (string-utf8 500))
    (difficulty-rating uint))
  (let
    ((workspace (unwrap! (map-get? workspaces { workspace-id: workspace-id }) err-not-found))
     (recording-id (+ (var-get recording-nonce) u1)))
    (asserts! (is-eq tx-sender (get performer workspace)) err-unauthorized)
    (asserts! (<= difficulty-rating u10) err-invalid-data)
    (map-set sight-reading-recordings
      { recording-id: recording-id }
      {
        workspace-id: workspace-id,
        performer: tx-sender,
        file-reference: file-reference,
        recording-uri: recording-uri,
        technical-notes: technical-notes,
        suggestions: suggestions,
        difficulty-rating: difficulty-rating,
        recorded-at: burn-block-height
      }
    )
    (var-set recording-nonce recording-id)
    (ok recording-id)
  )
)

;; Create chamber collaboration project
(define-public (create-chamber-project
    (lead-clarinetist principal)
    (project-title (string-utf8 100))
    (instrumentation (string-ascii 200))
    (performer-count uint)
    (description (string-utf8 500)))
  (let
    ((project-id (+ (var-get chamber-project-nonce) u1))
     (composer tx-sender))
    (asserts! (> performer-count u1) err-invalid-data)
    (map-set chamber-projects
      { project-id: project-id }
      {
        composer: composer,
        lead-clarinetist: lead-clarinetist,
        project-title: project-title,
        instrumentation: instrumentation,
        performer-count: performer-count,
        description: description,
        status: collaboration-active,
        created-at: burn-block-height
      }
    )
    ;; Add composer as participant
    (map-set chamber-participants
      { project-id: project-id, participant: composer }
      {
        instrument: "composer",
        role: "composer",
        joined-at: burn-block-height,
        confirmed: true
      }
    )
    ;; Add lead clarinetist as participant
    (map-set chamber-participants
      { project-id: project-id, participant: lead-clarinetist }
      {
        instrument: "clarinet",
        role: "lead",
        joined-at: burn-block-height,
        confirmed: false
      }
    )
    (var-set chamber-project-nonce project-id)
    (ok project-id)
  )
)

;; Add participant to chamber project
(define-public (add-chamber-participant
    (project-id uint)
    (participant principal)
    (instrument (string-ascii 50))
    (role (string-ascii 50)))
  (let
    ((project (unwrap! (map-get? chamber-projects { project-id: project-id }) err-not-found)))
    (asserts! (is-eq tx-sender (get composer project)) err-unauthorized)
    (asserts! (is-none (map-get? chamber-participants { project-id: project-id, participant: participant })) err-already-exists)
    (ok (map-set chamber-participants
      { project-id: project-id, participant: participant }
      {
        instrument: instrument,
        role: role,
        joined-at: burn-block-height,
        confirmed: false
      }
    ))
  )
)

;; Confirm participation in chamber project
(define-public (confirm-chamber-participation (project-id uint))
  (let
    ((participant-data (unwrap! (map-get? chamber-participants { project-id: project-id, participant: tx-sender }) err-not-found)))
    (ok (map-set chamber-participants
      { project-id: project-id, participant: tx-sender }
      (merge participant-data { confirmed: true })
    ))
  )
)

;; Record performance in database
(define-public (record-performance
    (work-title (string-utf8 100))
    (composer principal)
    (performers (list 10 principal))
    (venue (string-utf8 100))
    (performance-date uint)
    (is-premiere bool)
    (recording-uri (optional (string-ascii 200)))
    (program-notes (string-utf8 500))
    (workspace-reference (optional uint)))
  (let
    ((performance-id (+ (var-get performance-nonce) u1)))
    (asserts! (> (len performers) u0) err-invalid-data)
    (map-set performances
      { performance-id: performance-id }
      {
        work-title: work-title,
        composer: composer,
        performers: performers,
        venue: venue,
        performance-date: performance-date,
        is-premiere: is-premiere,
        recording-uri: recording-uri,
        program-notes: program-notes,
        workspace-reference: workspace-reference,
        created-at: burn-block-height
      }
    )
    (var-set performance-nonce performance-id)
    (ok performance-id)
  )
)

;; Add review for a performance
(define-public (add-performance-review
    (performance-id uint)
    (review-text (string-utf8 500))
    (rating uint)
    (would-recommend bool))
  (let
    ((performance (unwrap! (map-get? performances { performance-id: performance-id }) err-not-found)))
    (asserts! (<= rating u5) err-invalid-data)
    (ok (map-set performance-reviews
      { performance-id: performance-id, reviewer: tx-sender }
      {
        review-text: review-text,
        rating: rating,
        would-recommend: would-recommend,
        created-at: burn-block-height
      }
    ))
  )
)

;; Archive workspace
(define-public (archive-workspace (workspace-id uint))
  (let
    ((workspace (unwrap! (map-get? workspaces { workspace-id: workspace-id }) err-not-found)))
    (asserts! (is-workspace-participant workspace-id tx-sender) err-not-participant)
    (ok (map-set workspaces
      { workspace-id: workspace-id }
      (merge workspace { status: collaboration-archived })
    ))
  )
)


;; title: collaboration-tools-and-workshopping
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

