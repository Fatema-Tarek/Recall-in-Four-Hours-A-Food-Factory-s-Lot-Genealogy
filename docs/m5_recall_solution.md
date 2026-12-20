# Member 5 – Recall and Quarantine Module
## recall_event, quarantine_action, recall_notice

## 1. Entities
| Entity | An instance is... | Identified by... |
|---|---|---|
| RECALL_EVENT | one recall of one contaminated supplier lot | `recall_id`; status moves OPENED → TRACED → NOTIFIED → CLOSED |
| QUARANTINE_ACTION | one hold placed on one lot, batch, pack or pallet, maybe released later | `quarantine_id` |
| RECALL_NOTICE | one message about one recall to one distributor on one channel | `notice_id`; (`recall_id`, `distributor_id`, `channel`) is unique |

## 2. Relationships (two sentences each)
1. Each recall MUST be about exactly one ingredient lot. Each ingredient lot MAY be recalled one or more times.
   → the recall points at the lot; the batches and packs are found by tracing, not stored here.
2. Each quarantine action MUST hold exactly one of: a lot, a batch, a pack or a pallet. Each of these MAY be held one or more times.
   → one table with four nullable targets and a CHECK that exactly one is filled (`num_nonnulls(...) = 1`).
3. Each quarantine action MAY belong to one recall. Each recall MAY have one or more quarantine actions.
   → `recall_id` is nullable, because quality can hold a batch without a recall.
4. Each recall notice MUST be for exactly one recall and exactly one distributor. Each recall MAY have one or more notices, and each distributor MAY receive one or more notices.

## 3. Design decisions and rejected alternatives
| Decision | Alternative rejected | Why |
|---|---|---|
| One `quarantine_action` table with four nullable targets and `CHECK (num_nonnulls(...) = 1)` | Four tables (lot hold, batch hold, pack hold, pallet hold), or four columns filled freely | One register, so Q8 is one query with LEFT JOINs; the CHECK stops a row holding two things at once (test T9) |
| `recall_id` nullable on the quarantine | Every hold must belong to a recall | The metal-detector hold on B-013 is a quality action with no recall behind it, which is how it really happens |
| Status as a column, with a trigger that allows only OPENED → TRACED → NOTIFIED → CLOSED | Free-text status, or a status computed from the notices | The four-hour promise is a process; the database refuses a skipped step (T7) and refuses NOTIFIED with no notice or CLOSED with an unacknowledged distributor (T8) |
| The notice row is saved as PENDING before anything is sent, with `attempts`, `sent_at`, `acknowledged_at` | Send first, then record what happened | If the SMS provider is down the row still exists, so no distributor is silently forgotten; `attempts` keeps the retry (Upper Egypt Foods shows 2) |
| `channel` is SMS or EMAIL, unique on (recall, distributor, channel) | One row per distributor | The same distributor can be reached on both channels without duplicating the recall link |
| CHECKs that tie the status to the timestamps | Trust the application to fill the times | A row cannot claim SENT with no `sent_at`, or ACKNOWLEDGED with no `acknowledged_at`, or an acknowledgement before the send |
| Quarantine keeps `placed_date` and `released_date` | A boolean "is held" | Q7 asks what shipped while it was held, and that needs both dates |
| Recall status is the same State pattern used in the bonus design | Two different mechanisms in the core and in the design | The doctor can ask either one and get the same answer |

## 4. Assumptions (from interview.md Q11 and the story)
- One quarantine action holds exactly one thing. Holding a lot and its batches takes several actions.
- A quarantine can exist with no recall behind it (quality hold), and a recall can exist with no quarantine.
- `released_date` NULL means still held. There is no automatic release and no expiry.
- A recall is about a supplier lot, not a batch, because that is how the contamination arrives.
- Notices go out only; the distributor's reply is recorded as `acknowledged_at`, not as a message row.

## 5. 3NF check
Every non-key column depends on the whole key and nothing else:
- `recall_event`: reason, opened_date, closed_date and status depend on `recall_id`. The lot's code and supplier are not copied in, they are reached through `lot_id`.
- `quarantine_action`: the four target ids, the reason and the two dates depend on `quarantine_id`. No target's name or description is copied in.
- `recall_notice`: channel, delivery_status, attempts and the two timestamps depend on `notice_id`. The distributor's name and phone are NOT copied in, they are reached through `distributor_id`, which is what keeps a changed phone number in one place.

## 6. Sample data covers
- Recall 1 (flour lot 1) is NOTIFIED and still waiting on one distributor: Upper Egypt Foods is SENT with 2 attempts and no acknowledgement. Q6 shows a real gap, not an all-clean example.
- Recall 2 (hazelnut lot 14) is CLOSED, with every notice acknowledged by EMAIL.
- A lot quarantined after its goods had already shipped (lot 1, 20 Feb, released 2 Mar).
- A batch quarantined on the line (B-013, 4 to 20 Aug) where a pack still shipped in SH-014 and reworked dough went out in SH-015: those are the six rows of Q7.
- A pallet still in the warehouse and still held (PL-15), so Q8 shows "still held".
- Three distributors told by SMS and three by EMAIL, one of them after a failed first attempt.

## 7. Names other modules depend on
`recall_event.lot_id → ingredient_lot.lot_id`; `quarantine_action` references `ingredient_lot`, `production_batch`, `pack` and `pallet`; `recall_notice.distributor_id → distributor.distributor_id`.
Q5 to Q8 also read `batch_lot_usage`, `batch_rework`, `pallet_pack` and `shipment` from M3 and M4. If those key names change, the four foreign keys and Q5 to Q8 break.
