-- Learn-from-confirm mappings for Share to Ember (LinkedIn URL / name alias → contact).
CREATE TABLE "share_identity_maps" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "contact_id" UUID NOT NULL,
    "kind" VARCHAR(32) NOT NULL,
    "key" VARCHAR(2000) NOT NULL,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "share_identity_maps_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "share_identity_maps_user_id_kind_key_key" ON "share_identity_maps"("user_id", "kind", "key");
CREATE INDEX "share_identity_maps_user_id_kind_idx" ON "share_identity_maps"("user_id", "kind");
CREATE INDEX "share_identity_maps_contact_id_idx" ON "share_identity_maps"("contact_id");

ALTER TABLE "share_identity_maps" ADD CONSTRAINT "share_identity_maps_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "share_identity_maps" ADD CONSTRAINT "share_identity_maps_contact_id_fkey" FOREIGN KEY ("contact_id") REFERENCES "contacts"("id") ON DELETE CASCADE ON UPDATE CASCADE;
