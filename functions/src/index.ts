import { initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { onCall, HttpsError } from 'firebase-functions/v2/https';

initializeApp();
const db = getFirestore();

function requireUid(request: { auth?: { uid: string } | null }): string {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in is required.');
  return request.auth.uid;
}

export const createStudySession = onCall(async (request) => {
  const uid = requireUid(request);
  const { groupId, roomId, start, end, attendeeIds } = request.data as {
    groupId?: string; roomId?: string; start?: string; end?: string; attendeeIds?: string[];
  };
  if (!groupId || !roomId || typeof start !== 'string' || typeof end !== 'string' || !Array.isArray(attendeeIds)) {
    throw new HttpsError('invalid-argument', 'Missing session fields.');
  }
  const startDate = new Date(start), endDate = new Date(end);
  if (!Number.isFinite(startDate.getTime()) || !Number.isFinite(endDate.getTime()) || endDate <= startDate || startDate <= new Date()) {
    throw new HttpsError('invalid-argument', 'Session must have a valid future start and end.');
  }
  if (endDate.getTime() - startDate.getTime() > 8 * 60 * 60 * 1000) {
    throw new HttpsError('invalid-argument', 'A session cannot exceed eight hours.');
  }
  if (!attendeeIds.every((id) => typeof id === 'string' && id.length > 0))
    throw new HttpsError('invalid-argument', 'Attendee IDs must be non-empty strings.');
  const uniqueAttendees = [...new Set(attendeeIds)];
  if (uniqueAttendees.length === 0 || uniqueAttendees.length > 30 || !uniqueAttendees.includes(uid)) {
    throw new HttpsError('invalid-argument', 'Attendee list is invalid.');
  }
  const groupRef = db.collection('groups').doc(groupId);
  const roomRef = db.collection('rooms').doc(roomId);
  const sessionRef = db.collection('studySessions').doc();
  const sessionsQuery = db.collection('studySessions').where('status', 'in', ['scheduled', 'accepted']);

  await db.runTransaction(async (tx) => {
    const [groupSnap, roomSnap, sessionsSnap] = await Promise.all([
      tx.get(groupRef), tx.get(roomRef), tx.get(sessionsQuery),
    ]);
    if (!groupSnap.exists || !roomSnap.exists) throw new HttpsError('not-found', 'Group or room not found.');
    const group = groupSnap.data()!;
    const members = group.members as string[];
    if (!members.includes(uid) || uniqueAttendees.some((id) => !members.includes(id))) {
      throw new HttpsError('permission-denied', 'All attendees must belong to this group.');
    }
    const room = roomSnap.data()!;
    const capacity = Number(room.capacity);
    const occupancy = Number(room.currentOccupancy);
    const roomUpdatedAt = room.updatedAt as Timestamp | undefined;
    if (!Number.isInteger(capacity) || capacity < uniqueAttendees.length ||
        !Number.isInteger(occupancy) || occupancy < 0 || occupancy >= capacity ||
        !roomUpdatedAt || Timestamp.now().toMillis() - roomUpdatedAt.toMillis() > 15 * 60 * 1000) {
      throw new HttpsError('failed-precondition', 'Room capacity or occupancy is unavailable.');
    }
    for (const doc of sessionsSnap.docs) {
      const existing = doc.data();
      const oldStart = (existing.start as Timestamp).toDate();
      const oldEnd = (existing.end as Timestamp).toDate();
      const overlaps = startDate < oldEnd && endDate > oldStart;
      const sameRoom = existing.roomId === roomId;
      const sharedAttendee = uniqueAttendees.some((id) => (existing.attendeeIds as string[]).includes(id));
      if (overlaps && (sameRoom || sharedAttendee)) {
        throw new HttpsError('already-exists', 'The room or one of the attendees has a scheduling conflict.');
      }
    }
    tx.create(sessionRef, {
      groupId, roomId, creatorId: uid, attendeeIds: uniqueAttendees,
      start: Timestamp.fromDate(startDate), end: Timestamp.fromDate(endDate),
      status: 'scheduled', createdAt: Timestamp.now(),
    });
    tx.create(groupRef.collection('sessions').doc(sessionRef.id), {
      start: Timestamp.fromDate(startDate), end: Timestamp.fromDate(endDate),
      roomId, attendeeIds: uniqueAttendees, status: 'scheduled', creatorId: uid,
    });
  });
  return { sessionId: sessionRef.id };
});

export const joinStudyGroup = onCall(async (request) => {
  const uid = requireUid(request);
  const { groupId } = request.data as { groupId?: string };
  if (!groupId || typeof groupId !== 'string') throw new HttpsError('invalid-argument', 'Group ID is required.');
  const ref = db.collection('groups').doc(groupId);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError('not-found', 'Group not found.');
    const data = snap.data()!;
    const members = (data.members ?? []) as string[];
    if (members.includes(uid)) return;
    if (members.length >= Number(data.capacity)) throw new HttpsError('resource-exhausted', 'This group is full.');
    tx.update(ref, { members: [...members, uid] });
  });
  return { ok: true };
});

export const leaveStudyGroup = onCall(async (request) => {
  const uid = requireUid(request);
  const { groupId } = request.data as { groupId?: string };
  if (!groupId || typeof groupId !== 'string') throw new HttpsError('invalid-argument', 'Group ID is required.');
  const ref = db.collection('groups').doc(groupId);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return;
    const data = snap.data()!; const members = (data.members ?? []) as string[];
    if (data.owner === uid) throw new HttpsError('failed-precondition', 'The group owner cannot leave. Delete the group or transfer ownership first.');
    if (members.includes(uid)) tx.update(ref, { members: members.filter((id) => id !== uid) });
  });
  return { ok: true };
});

export const updateStudySession = onCall(async (request) => {
  const uid = requireUid(request);
  const { groupId, sessionId, action, start, end, roomId } = request.data as {
    groupId?: string; sessionId?: string; action?: string; start?: string; end?: string; roomId?: string;
  };
  if (!groupId || !sessionId || !['accept', 'cancel', 'revise'].includes(action ?? ''))
    throw new HttpsError('invalid-argument', 'Invalid session update.');
  const groupRef = db.collection('groups').doc(groupId);
  const sessionRef = groupRef.collection('sessions').doc(sessionId);
  const globalRef = db.collection('studySessions').doc(sessionId);
  await db.runTransaction(async (tx) => {
    const [groupSnap, sessionSnap] = await Promise.all([tx.get(groupRef), tx.get(sessionRef)]);
    if (!groupSnap.exists || !sessionSnap.exists) throw new HttpsError('not-found', 'Group or session not found.');
    const group = groupSnap.data()!;
    if (!(group.members as string[]).includes(uid)) throw new HttpsError('permission-denied', 'Group membership required.');
    const old = sessionSnap.data()!;
    if (old.status === 'cancelled') throw new HttpsError('failed-precondition', 'Cancelled sessions cannot be changed.');
    if (action === 'accept') {
      tx.update(sessionRef, { status: 'accepted', acceptedBy: uid, updatedAt: Timestamp.now() });
      tx.update(globalRef, { status: 'accepted', acceptedBy: uid, updatedAt: Timestamp.now() });
    } else if (action === 'cancel') {
      if (old.creatorId !== uid && group.owner !== uid) throw new HttpsError('permission-denied', 'Only the creator or group owner can cancel.');
      tx.update(sessionRef, { status: 'cancelled', updatedAt: Timestamp.now() });
      tx.update(globalRef, { status: 'cancelled', updatedAt: Timestamp.now() });
    } else {
      if (old.creatorId !== uid && group.owner !== uid) throw new HttpsError('permission-denied', 'Only the creator or group owner can revise.');
      if (!start || !end || !roomId) throw new HttpsError('invalid-argument', 'Revised time and room are required.');
      const s = new Date(start), e = new Date(end);
      if (!Number.isFinite(s.getTime()) || !Number.isFinite(e.getTime()) || e <= s || s <= new Date() || e.getTime()-s.getTime()>8*60*60*1000)
        throw new HttpsError('invalid-argument', 'Revised session time is invalid.');
      const roomRef = db.collection('rooms').doc(roomId);
      const roomSnap = await tx.get(roomRef);
      if (!roomSnap.exists) throw new HttpsError('not-found', 'Room not found.');
      const room = roomSnap.data()!;
      const roomUpdatedAt = room.updatedAt as Timestamp | undefined;
      if (!Number.isInteger(Number(room.capacity)) || Number(room.capacity) < (old.attendeeIds as string[]).length || !Number.isInteger(Number(room.currentOccupancy)) || Number(room.currentOccupancy) < 0 || Number(room.currentOccupancy) >= Number(room.capacity) || !roomUpdatedAt || Timestamp.now().toMillis() - roomUpdatedAt.toMillis() > 15 * 60 * 1000)
        throw new HttpsError('failed-precondition', 'Room capacity or occupancy is unavailable.');
      const sessionsSnap = await tx.get(db.collection('studySessions').where('status', 'in', ['scheduled','accepted']));
      for (const doc of sessionsSnap.docs) {
        if (doc.id === sessionId) continue;
        const item = doc.data(); const a=(item.start as Timestamp).toDate(), b=(item.end as Timestamp).toDate();
        if (s < b && e > a && (item.roomId === roomId || (item.attendeeIds as string[]).some((id)=> (old.attendeeIds as string[]).includes(id))))
          throw new HttpsError('already-exists', 'The revised time conflicts with another session.');
      }
      const update = { start: Timestamp.fromDate(s), end: Timestamp.fromDate(e), roomId, status: 'scheduled', updatedAt: Timestamp.now() };
      tx.update(sessionRef, update); tx.update(globalRef, update);
    }
  });
  return { ok: true };
});

export const updateSharedTimer = onCall(async (request) => {
  const uid = requireUid(request);
  const { groupId, action, durationSeconds } = request.data as {
    groupId?: string; action?: string; durationSeconds?: number;
  };
  if (!groupId || !['start', 'pause', 'resume', 'reset'].includes(action ?? '')) {
    throw new HttpsError('invalid-argument', 'Invalid timer request.');
  }
  const groupRef = db.collection('groups').doc(groupId);
  const timerRef = groupRef.collection('timer').doc('current');
  await db.runTransaction(async (tx) => {
    const [groupSnap, timerSnap] = await Promise.all([tx.get(groupRef), tx.get(timerRef)]);
    if (!groupSnap.exists || !(groupSnap.data()!.members as string[]).includes(uid)) {
      throw new HttpsError('permission-denied', 'Only group members can control this timer.');
    }
    const old = timerSnap.data() ?? {};
    const now = Timestamp.now();
    let state = 'idle', remainingSeconds = 0, endsAt: Timestamp | null = null;
    if (action === 'start') {
      if (!Number.isInteger(durationSeconds) || durationSeconds! < 60 || durationSeconds! > 4 * 60 * 60) {
        throw new HttpsError('invalid-argument', 'Duration must be between 1 minute and 4 hours.');
      }
      state = 'running'; remainingSeconds = durationSeconds!;
      endsAt = Timestamp.fromMillis(now.toMillis() + remainingSeconds * 1000);
    } else if (action === 'pause') {
      const oldEnd = old.endsAt as Timestamp | undefined;
      remainingSeconds = old.state === 'running' && oldEnd ? Math.max(0, Math.ceil((oldEnd.toMillis() - now.toMillis()) / 1000)) : Number(old.remainingSeconds ?? 0);
      state = 'paused';
    } else if (action === 'resume') {
      remainingSeconds = Number(old.remainingSeconds ?? 0);
      if (remainingSeconds <= 0) throw new HttpsError('failed-precondition', 'There is no remaining time to resume.');
      state = 'running'; endsAt = Timestamp.fromMillis(now.toMillis() + remainingSeconds * 1000);
    }
    tx.set(timerRef, { state, remainingSeconds, endsAt, updatedAt: now, updatedBy: uid }, { merge: true });
  });
  return { ok: true };
});
