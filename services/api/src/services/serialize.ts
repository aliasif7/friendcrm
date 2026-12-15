import { Contact, ReachOutEvent, User } from "@prisma/client";
import { computeWarmth, homeBucket, WarmthStatus, HomeBucket } from "../lib/cadence";

/** Public API DTOs. Field names are camelCase JSON matching the Flutter models. */

export function serializeUser(user: User) {
  return {
    id: user.id,
    email: user.email,
    displayName: user.displayName,
    timezone: user.timezone,
    dailyReminderEnabled: user.dailyReminderEnabled,
    dailyReminderTime: user.dailyReminderTime,
    createdAt: user.createdAt.toISOString(),
    updatedAt: user.updatedAt.toISOString(),
  };
}

export function serializeContact(
  contact: Contact,
  now = new Date(),
): ContactDto {
  const warmth = computeWarmth({
    cadenceDays: contact.cadenceDays,
    lastContactedAt: contact.lastContactedAt,
    nextDueAt: contact.nextDueAt,
    archivedAt: contact.archivedAt,
    now,
  });
  const bucket = homeBucket({
    cadenceDays: contact.cadenceDays,
    lastContactedAt: contact.lastContactedAt,
    nextDueAt: contact.nextDueAt,
    archivedAt: contact.archivedAt,
    now,
  });

  return {
    id: contact.id,
    name: contact.name,
    howYouKnowThem: contact.howYouKnowThem,
    notes: contact.notes,
    email: contact.email,
    phone: contact.phone,
    preferredChannel: contact.preferredChannel,
    cadenceDays: contact.cadenceDays,
    lastContactedAt: contact.lastContactedAt?.toISOString() ?? null,
    nextDueAt: contact.nextDueAt?.toISOString() ?? null,
    archivedAt: contact.archivedAt?.toISOString() ?? null,
    mutedUntil: contact.mutedUntil?.toISOString() ?? null,
    photoData: contact.photoData ?? null,
    warmth,
    homeBucket: bucket,
    createdAt: contact.createdAt.toISOString(),
    updatedAt: contact.updatedAt.toISOString(),
  };
}

export type ContactDto = {
  id: string;
  name: string;
  howYouKnowThem: string | null;
  notes: string | null;
  email: string | null;
  phone: string | null;
  preferredChannel: string | null;
  cadenceDays: number | null;
  lastContactedAt: string | null;
  nextDueAt: string | null;
  archivedAt: string | null;
  mutedUntil: string | null;
  photoData: string | null;
  warmth: WarmthStatus;
  homeBucket: HomeBucket | null;
  createdAt: string;
  updatedAt: string;
};

export function serializeReachOut(event: ReachOutEvent) {
  return {
    id: event.id,
    contactId: event.contactId,
    kind: event.kind,
    contactedAt: event.contactedAt.toISOString(),
    note: event.note,
    snoozeDays: event.snoozeDays ?? null,
    createdAt: event.createdAt.toISOString(),
  };
}
