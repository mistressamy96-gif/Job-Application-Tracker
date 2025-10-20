;; Follow-up Reminder Contract
;; Schedule and remind about interview follow-ups and responses

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-invalid-input (err u203))
(define-constant err-already-exists (err u204))
(define-constant err-invalid-reminder-type (err u205))
(define-constant err-invalid-priority (err u206))

;; Data Variables
(define-data-var next-reminder-id uint u1)
(define-data-var next-interview-id uint u1)
(define-data-var total-reminders uint u0)
(define-data-var total-interviews uint u0)

;; Data Maps
(define-map follow-up-reminders
    uint
    {
        user: principal,
        application-id: uint,
        reminder-type: (string-utf8 30),
        title: (string-utf8 100),
        description: (string-utf8 300),
        due-date: uint,
        priority: (string-utf8 10),
        is-completed: bool,
        completion-date: uint,
        created-at: uint,
        updated-at: uint,
        company-name: (string-utf8 100),
        contact-person: (string-utf8 100),
        notes: (string-utf8 200)
    }
)

(define-map interview-schedules
    uint
    {
        user: principal,
        application-id: uint,
        interview-type: (string-utf8 30),
        interview-date: uint,
        interview-time: (string-utf8 20),
        location: (string-utf8 200),
        interviewer-name: (string-utf8 100),
        interviewer-title: (string-utf8 100),
        interview-format: (string-utf8 20),
        duration-minutes: uint,
        preparation-notes: (string-utf8 500),
        questions-to-ask: (string-utf8 500),
        is-completed: bool,
        outcome: (string-utf8 50),
        feedback: (string-utf8 500),
        created-at: uint,
        updated-at: uint
    }
)

(define-map user-reminder-counts principal uint)
(define-map user-interview-counts principal uint)
(define-map reminder-type-counts (string-utf8 30) uint)
(define-map user-follow-up-stats
    principal
    {
        total-reminders: uint,
        completed-reminders: uint,
        pending-reminders: uint,
        overdue-reminders: uint,
        total-interviews: uint,
        completed-interviews: uint,
        success-rate: uint,
        last-activity: uint
    }
)

(define-map communication-log
    { user: principal, application-id: uint, sequence: uint }
    {
        communication-type: (string-utf8 30),
        date: uint,
        subject: (string-utf8 100),
        content: (string-utf8 500),
        recipient: (string-utf8 100),
        status: (string-utf8 20),
        response-received: bool,
        response-date: uint
    }
)

;; Private Functions
(define-private (is-valid-reminder-type (reminder-type (string-utf8 30)))
    (or
        (is-eq reminder-type u"interview-prep")
        (is-eq reminder-type u"thank-you-note")
        (is-eq reminder-type u"follow-up-call")
        (is-eq reminder-type u"application-follow-up")
        (is-eq reminder-type u"salary-negotiation")
        (is-eq reminder-type u"reference-check")
        (is-eq reminder-type u"background-check")
        (is-eq reminder-type u"general-follow-up")
    )
)

(define-private (is-valid-priority (priority (string-utf8 10)))
    (or
        (is-eq priority u"low")
        (is-eq priority u"medium")
        (is-eq priority u"high")
        (is-eq priority u"urgent")
    )
)

(define-private (is-valid-interview-type (interview-type (string-utf8 30)))
    (or
        (is-eq interview-type u"phone-screening")
        (is-eq interview-type u"video-call")
        (is-eq interview-type u"in-person")
        (is-eq interview-type u"technical-interview")
        (is-eq interview-type u"behavioral-interview")
        (is-eq interview-type u"panel-interview")
        (is-eq interview-type u"final-interview")
        (is-eq interview-type u"informal-meeting")
    )
)

(define-private (is-valid-interview-format (format (string-utf8 20)))
    (or
        (is-eq format u"remote")
        (is-eq format u"on-site")
        (is-eq format u"hybrid")
    )
)

(define-private (update-user-follow-up-stats (user principal) (reminder-added bool) (reminder-completed bool))
    (let
        (
            (current-stats (default-to
                {
                    total-reminders: u0,
                    completed-reminders: u0,
                    pending-reminders: u0,
                    overdue-reminders: u0,
                    total-interviews: u0,
                    completed-interviews: u0,
                    success-rate: u0,
                    last-activity: u0
                }
                (map-get? user-follow-up-stats user)
            ))
            (new-total (if reminder-added
                (+ (get total-reminders current-stats) u1)
                (get total-reminders current-stats)
            ))
            (new-completed (if reminder-completed
                (+ (get completed-reminders current-stats) u1)
                (get completed-reminders current-stats)
            ))
            (new-pending (if reminder-added
                (+ (get pending-reminders current-stats) u1)
                (if reminder-completed
                    (- (get pending-reminders current-stats) u1)
                    (get pending-reminders current-stats)
                )
            ))
        )
        (map-set user-follow-up-stats user
            {
                total-reminders: new-total,
                completed-reminders: new-completed,
                pending-reminders: new-pending,
                overdue-reminders: (get overdue-reminders current-stats),
                total-interviews: (get total-interviews current-stats),
                completed-interviews: (get completed-interviews current-stats),
                success-rate: (if (> new-total u0)
                    (/ (* new-completed u100) new-total)
                    u0
                ),
                last-activity: stacks-block-height
            }
        )
        (ok true)
    )
)

;; Public Functions

;; Create a follow-up reminder
(define-public (set-follow-up-reminder
    (application-id uint)
    (reminder-type (string-utf8 30))
    (title (string-utf8 100))
    (description (string-utf8 300))
    (due-date uint)
    (priority (string-utf8 10))
    (company-name (string-utf8 100))
    (contact-person (string-utf8 100))
    (notes (string-utf8 200))
)
    (let
        (
            (reminder-id (var-get next-reminder-id))
            (current-time stacks-block-height)
        )
        (asserts! (is-valid-reminder-type reminder-type) err-invalid-reminder-type)
        (asserts! (is-valid-priority priority) err-invalid-priority)
        (asserts! (> due-date current-time) err-invalid-input)
        (asserts! (> (len title) u0) err-invalid-input)
        (asserts! (> application-id u0) err-invalid-input)
        
        (map-set follow-up-reminders reminder-id
            {
                user: tx-sender,
                application-id: application-id,
                reminder-type: reminder-type,
                title: title,
                description: description,
                due-date: due-date,
                priority: priority,
                is-completed: false,
                completion-date: u0,
                created-at: current-time,
                updated-at: current-time,
                company-name: company-name,
                contact-person: contact-person,
                notes: notes
            }
        )
        
        ;; Update counters
        (var-set next-reminder-id (+ reminder-id u1))
        (var-set total-reminders (+ (var-get total-reminders) u1))
        
        ;; Update user reminder count
        (map-set user-reminder-counts tx-sender
            (+ (default-to u0 (map-get? user-reminder-counts tx-sender)) u1)
        )
        
        ;; Update reminder type count
        (map-set reminder-type-counts reminder-type
            (+ (default-to u0 (map-get? reminder-type-counts reminder-type)) u1)
        )
        
        ;; Update user follow-up statistics
        (unwrap! (update-user-follow-up-stats tx-sender true false) err-invalid-input)
        
        (ok reminder-id)
    )
)

;; Mark reminder as completed
(define-public (mark-reminder-completed (reminder-id uint) (completion-notes (string-utf8 200)))
    (let
        (
            (reminder (unwrap! (map-get? follow-up-reminders reminder-id) err-not-found))
        )
        (asserts! (is-eq (get user reminder) tx-sender) err-unauthorized)
        (asserts! (not (get is-completed reminder)) err-already-exists)
        
        (map-set follow-up-reminders reminder-id
            (merge reminder
                {
                    is-completed: true,
                    completion-date: stacks-block-height,
                    updated-at: stacks-block-height,
                    notes: completion-notes
                }
            )
        )
        
        ;; Update user follow-up statistics
        (unwrap! (update-user-follow-up-stats tx-sender false true) err-invalid-input)
        
        (ok true)
    )
)

;; Schedule an interview
(define-public (schedule-interview
    (application-id uint)
    (interview-type (string-utf8 30))
    (interview-date uint)
    (interview-time (string-utf8 20))
    (location (string-utf8 200))
    (interviewer-name (string-utf8 100))
    (interviewer-title (string-utf8 100))
    (interview-format (string-utf8 20))
    (duration-minutes uint)
    (preparation-notes (string-utf8 500))
)
    (let
        (
            (interview-id (var-get next-interview-id))
            (current-time stacks-block-height)
        )
        (asserts! (is-valid-interview-type interview-type) err-invalid-input)
        (asserts! (is-valid-interview-format interview-format) err-invalid-input)
        (asserts! (> interview-date current-time) err-invalid-input)
        (asserts! (> application-id u0) err-invalid-input)
        (asserts! (> duration-minutes u0) err-invalid-input)
        
        (map-set interview-schedules interview-id
            {
                user: tx-sender,
                application-id: application-id,
                interview-type: interview-type,
                interview-date: interview-date,
                interview-time: interview-time,
                location: location,
                interviewer-name: interviewer-name,
                interviewer-title: interviewer-title,
                interview-format: interview-format,
                duration-minutes: duration-minutes,
                preparation-notes: preparation-notes,
                questions-to-ask: u"",
                is-completed: false,
                outcome: u"",
                feedback: u"",
                created-at: current-time,
                updated-at: current-time
            }
        )
        
        ;; Update counters
        (var-set next-interview-id (+ interview-id u1))
        (var-set total-interviews (+ (var-get total-interviews) u1))
        
        ;; Update user interview count
        (map-set user-interview-counts tx-sender
            (+ (default-to u0 (map-get? user-interview-counts tx-sender)) u1)
        )
        
        (ok interview-id)
    )
)

;; Update interview outcome
(define-public (update-interview-outcome
    (interview-id uint)
    (outcome (string-utf8 50))
    (feedback (string-utf8 500))
    (questions-asked (string-utf8 500))
)
    (let
        (
            (interview (unwrap! (map-get? interview-schedules interview-id) err-not-found))
        )
        (asserts! (is-eq (get user interview) tx-sender) err-unauthorized)
        
        (map-set interview-schedules interview-id
            (merge interview
                {
                    is-completed: true,
                    outcome: outcome,
                    feedback: feedback,
                    questions-to-ask: questions-asked,
                    updated-at: stacks-block-height
                }
            )
        )
        
        (ok true)
    )
)

;; Log communication with employer
(define-public (track-communication
    (application-id uint)
    (communication-type (string-utf8 30))
    (subject (string-utf8 100))
    (content (string-utf8 500))
    (recipient (string-utf8 100))
)
    (let
        (
            (sequence u1) ;; Simplified - in practice would be calculated
        )
        (asserts! (> application-id u0) err-invalid-input)
        (asserts! (> (len subject) u0) err-invalid-input)
        
        (map-set communication-log
            { user: tx-sender, application-id: application-id, sequence: sequence }
            {
                communication-type: communication-type,
                date: stacks-block-height,
                subject: subject,
                content: content,
                recipient: recipient,
                status: u"sent",
                response-received: false,
                response-date: u0
            }
        )
        
        (ok true)
    )
)

;; Update communication status
(define-public (update-communication-status
    (application-id uint)
    (sequence uint)
    (response-received bool)
    (response-date uint)
)
    (let
        (
            (communication (unwrap! (map-get? communication-log
                { user: tx-sender, application-id: application-id, sequence: sequence }
            ) err-not-found))
        )
        (map-set communication-log
            { user: tx-sender, application-id: application-id, sequence: sequence }
            (merge communication
                {
                    response-received: response-received,
                    response-date: response-date,
                    status: (if response-received u"responded" u"pending")
                }
            )
        )
        
        (ok true)
    )
)

;; Update reminder due date
(define-public (update-reminder-due-date (reminder-id uint) (new-due-date uint))
    (let
        (
            (reminder (unwrap! (map-get? follow-up-reminders reminder-id) err-not-found))
        )
        (asserts! (is-eq (get user reminder) tx-sender) err-unauthorized)
        (asserts! (not (get is-completed reminder)) err-invalid-input)
        (asserts! (> new-due-date stacks-block-height) err-invalid-input)
        
        (map-set follow-up-reminders reminder-id
            (merge reminder
                {
                    due-date: new-due-date,
                    updated-at: stacks-block-height
                }
            )
        )
        
        (ok true)
    )
)

;; Delete reminder (only if not completed and within 24 hours)
(define-public (delete-reminder (reminder-id uint))
    (let
        (
            (reminder (unwrap! (map-get? follow-up-reminders reminder-id) err-not-found))
        )
        (asserts! (is-eq (get user reminder) tx-sender) err-unauthorized)
        (asserts! (not (get is-completed reminder)) err-invalid-input)
        (asserts! (< (- stacks-block-height (get created-at reminder)) u144) err-invalid-input) ;; ~1 day
        
        ;; Update counters
        (var-set total-reminders (- (var-get total-reminders) u1))
        
        ;; Update user reminder count
        (let ((current-count (default-to u1 (map-get? user-reminder-counts tx-sender))))
            (map-set user-reminder-counts tx-sender
                (if (> current-count u0) (- current-count u1) u0)
            )
        )
        
        (map-delete follow-up-reminders reminder-id)
        
        (ok true)
    )
)

;; Read-only functions

;; Get reminder by ID
(define-read-only (get-reminder (reminder-id uint))
    (map-get? follow-up-reminders reminder-id)
)

;; Get interview by ID
(define-read-only (get-interview (interview-id uint))
    (map-get? interview-schedules interview-id)
)

;; Get user's reminder count
(define-read-only (get-user-reminder-count (user principal))
    (default-to u0 (map-get? user-reminder-counts user))
)

;; Get user's interview count
(define-read-only (get-user-interview-count (user principal))
    (default-to u0 (map-get? user-interview-counts user))
)

;; Get user follow-up statistics
(define-read-only (get-user-follow-up-stats (user principal))
    (map-get? user-follow-up-stats user)
)

;; Get communication log entry
(define-read-only (get-communication-log (user principal) (application-id uint) (sequence uint))
    (map-get? communication-log { user: user, application-id: application-id, sequence: sequence })
)

;; Get reminder type count
(define-read-only (get-reminder-type-count (reminder-type (string-utf8 30)))
    (default-to u0 (map-get? reminder-type-counts reminder-type))
)

;; Get total reminders
(define-read-only (get-total-reminders)
    (var-get total-reminders)
)

;; Get total interviews
(define-read-only (get-total-interviews)
    (var-get total-interviews)
)

;; Check if reminder is overdue
(define-read-only (is-reminder-overdue (reminder-id uint))
    (match (map-get? follow-up-reminders reminder-id)
        reminder
        (and
            (not (get is-completed reminder))
            (< (get due-date reminder) stacks-block-height)
        )
        false
    )
)

;; Get pending reminders count for user
(define-read-only (get-pending-reminders-count (user principal))
    (match (map-get? user-follow-up-stats user)
        stats (get pending-reminders stats)
        u0
    )
)

;; Get completion rate for user
(define-read-only (get-user-completion-rate (user principal))
    (match (map-get? user-follow-up-stats user)
        stats
        (let
            (
                (total (get total-reminders stats))
                (completed (get completed-reminders stats))
            )
            (if (> total u0)
                (/ (* completed u100) total)
                u0
            )
        )
        u0
    )
)

;; Check if user owns reminder
(define-read-only (is-reminder-owner (reminder-id uint) (user principal))
    (match (map-get? follow-up-reminders reminder-id)
        reminder (is-eq (get user reminder) user)
        false
    )
)

;; Get days until interview
(define-read-only (get-days-until-interview (interview-id uint))
    (match (map-get? interview-schedules interview-id)
        interview
        (let
            (
                (interview-date (get interview-date interview))
                (current-date stacks-block-height)
            )
            (if (> interview-date current-date)
                (- interview-date current-date)
                u0
            )
        )
        u0
    )
)

;; title: follow-up-reminder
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

