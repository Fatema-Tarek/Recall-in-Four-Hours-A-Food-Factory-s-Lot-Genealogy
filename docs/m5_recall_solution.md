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


## 8. Answers to the teach-back questions

1. **Why is the status a column with a trigger, and not computed from the notices?** Because two of the four steps cannot be seen in the notices at all. TRACED means the factory knows the blast radius of the lot, and no notice row proves that. CLOSED is a decision by the QA manager and it carries a closing date. If the status were computed from the notices, a recall would jump to NOTIFIED the moment one row was inserted, even before anything was sent, and it could never show TRACED. So the status is stored, and the trigger keeps the stored value honest: one step forward only, NOTIFIED needs at least one notice, and CLOSED needs every notice acknowledged (tests T7 and T8). A CHECK also ties closed_date to CLOSED, so a closed recall always has its date.
2. **Why is the notice row saved as PENDING before anything is sent?** The four-hour promise is about not losing a distributor. If we sent first and recorded afterwards, a provider outage would erase the fact that somebody still has to be told. So the intent is written first, and the delivery is recorded on the same row: attempts, sent_at, acknowledged_at and delivery_status. A failure leaves a FAILED row that still appears in Q6 as a gap, and attempts keeps the retry count, which is why Upper Egypt Foods shows 2 attempts: the first try failed and the second one worked.
3. **Why one quarantine table with four nullable targets and a CHECK, instead of four tables?** A hold is one business action whatever it is placed on, so it belongs in one register. Four tables would need a UNION in Q7 and Q8, and they would let the same hold be written twice. The CHECK num_nonnulls(...) = 1 makes "exactly one target" a rule of the database instead of a habit of the application, and T9 shows a row holding a lot and a pallet at the same time being refused. Four free columns would allow two targets in one row, or none at all.
4. **What is the difference between TRACED and NOTIFIED?** TRACED is internal: we know the batches, packs, pallets, shipments and distributors the lot reached, and Q1 and Q6 compute exactly that. NOTIFIED is external: every one of those distributors has at least one notice row. The two are separate because tracing takes minutes and acknowledgements take hours, and a recall has to be able to say "we know who must be told" before it can say "they were told". The trigger refuses NOTIFIED when there is no notice at all, so the second state can never be claimed without the first having produced something.
5. **Why does Q6 use a LEFT JOIN?** The distributors come from the genealogy of the recalled lot (batches, then packs, then shipments, then distributors), not from recall_notice. An inner join would drop exactly the distributor nobody has told yet, which is the row the QA manager is looking for. The LEFT JOIN keeps every affected distributor and COALESCE prints NOT NOTIFIED where the notice is missing. The question Q6 answers is "who must be told, and how far did we get", not "what did we send".
6. **What happens if the SMS provider is down?** Nothing is lost and nothing is silently forgotten. The notice row is already there as PENDING, each retry adds one to attempts with back-off, and if SMS keeps failing the same distributor is sent EMAIL, which is a second row because channel is part of the unique key. The recall cannot reach CLOSED while a notice is not ACKNOWLEDGED (T8), so the outage shows up as a recall stuck in NOTIFIED with a visible gap instead of a closed recall with an untold distributor. And Q6 still prints the distributor list with phone numbers, so the QA manager can phone them by hand.
7. **Why does recall_event point at the lot, and not store the batches and packs?** Because the affected batches and packs are not facts about the recall. They are the result of a trace over Production and Distribution data that keeps changing, through rework and re-palletizing, and a stored copy would drift away from the tables that own it. The path is already in the model: recall to lot, then batch_lot_usage, then batch_rework, then pack, then pallet_pack, then shipment, then distributor. So the recall stores the starting point and the dates, and Q1 and Q6 walk the path with a recursive CTE, which always answers from current data.
8. **Why is recall_id nullable on quarantine_action?** Because a quality hold exists without a recall. The metal detector alarm on B-013 held a batch with no recall behind it, and that is how it really happens on the line. If recall_id were NOT NULL, QA would have to open a fake recall just to hold a batch, and it would then appear in the recall reports as a real one. The client's relationship says a quarantine may belong to a recall, and a nullable foreign key is how "may" is written in a table.
9. **Why keep placed_date and released_date instead of a boolean "is held"?** Because Q7 asks what shipped while it was held, and that is a time range, not a current state: shipped after placed_date and before released_date. A boolean can only answer now, so it would lose every hold that has already been released, including the lot 1 quarantine that was placed after its goods had left. A NULL released_date means still held, which is how Q8 prints PL-15 as still held, and there is no automatic release: a hold ends when a person records the release date.
10. **Why does Q1 follow rework, and why keep pallets a pack was later moved off?** Two things in the data. First, contamination travels through dough: flour from lot 4 reaches B-008 and B-009 only because the dough of B-007 was reworked into them, so the recursive part follows batch_rework, and it follows chains of any length, not just one step. Second, a pack that sat on PL-12 and was moved to PL-13 means PL-12 held contaminated goods at some point, so it has to be checked too; that is why the query joins pallet_pack without filtering on removed_date, and prints still_on_this_pallet so the team knows where the pack is now.
