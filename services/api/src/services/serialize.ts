import { Contact, ContactGroup, ReachOutEvent, User } from "@prisma/client";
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
    linkedinUrl: contact.linkedinUrl ?? null,
    instagramHandle: contact.instagramHandle ?? null,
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
  linkedinUrl: string | null;
  instagramHandle: string | null;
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
    updateType: event.updateType ?? null,
    sourceUrl: event.sourceUrl ?? null,
    imageData: event.imageData ?? null,
    createdAt: event.createdAt.toISOString(),
  };
}

export type ContactGroupMemberDto = {
  contactId: string;
  name: string;
  photoData: string | null;
  warmth: WarmthStatus;
  homeBucket: HomeBucket | null;
};

export type ContactGroupDto = {
  id: string;
  name: string;
  notes: string | null;
  cadenceDays: number | null;
  lastMessagedAt: string | null;
  nextDueAt: string | null;
  mutedUntil: string | null;
  warmth: WarmthStatus;
  homeBucket: HomeBucket | null;
  memberCount: number;
  members: ContactGroupMemberDto[];
  createdAt: string;
  updatedAt: string;
};

type GroupWithMembers = ContactGroup & {
  members?: Array<{
    contactId: string;
    contact?: Contact;
  }>;
  _count?: { members: number };
};

/**
 * Serialize a contact group. Reuses contact cadence/warmth rules with
 * lastMessagedAt standing in for lastContactedAt.
 */
export function serializeGroup(
  group: GroupWithMembers,
  now = new Date(),
): ContactGroupDto {
  const warmth = computeWarmth({
    cadenceDays: group.cadenceDays,
    lastContactedAt: group.lastMessagedAt,
    nextDueAt: group.nextDueAt,
    archivedAt: null,
    now,
  });
  const bucket = homeBucket({
    cadenceDays: group.cadenceDays,
    lastContactedAt: group.lastMessagedAt,
    nextDueAt: group.nextDueAt,
    archivedAt: null,
    now,
  });

  const members: ContactGroupMemberDto[] = (group.members ?? [])
    .map((m) => {
      const c = m.contact;
      if (!c) return null;
      return {
        contactId: c.id,
        name: c.name,
        photoData: c.photoData ?? null,
        warmth: computeWarmth({
          cadenceDays: c.cadenceDays,
          lastContactedAt: c.lastContactedAt,
          nextDueAt: c.nextDueAt,
          archivedAt: c.archivedAt,
          now,
        }),
        homeBucket: homeBucket({
          cadenceDays: c.cadenceDays,
          lastContactedAt: c.lastContactedAt,
          nextDueAt: c.nextDueAt,
          archivedAt: c.archivedAt,
          now,
        }),
      };
    })
    .filter((m): m is ContactGroupMemberDto => m != null);

  const memberCount = group._count?.members ?? members.length;

  return {
    id: group.id,
    name: group.name,
    notes: group.notes,
    cadenceDays: group.cadenceDays,
    lastMessagedAt: group.lastMessagedAt?.toISOString() ?? null,
    nextDueAt: group.nextDueAt?.toISOString() ?? null,
    mutedUntil: group.mutedUntil?.toISOString() ?? null,
    warmth,
    homeBucket: bucket,
    memberCount,
    members,
    createdAt: group.createdAt.toISOString(),
    updatedAt: group.updatedAt.toISOString(),
  };
}
