CREATE TABLE "server_setting" (
	"key" text PRIMARY KEY NOT NULL,
	"value" jsonb NOT NULL,
	"created_at" timestamp with time zone NOT NULL
);
--> statement-breakpoint
INSERT INTO "server_setting" ("key", "value", "created_at") SELECT 'open_signup', 'true'::jsonb, now() WHERE (SELECT count(*) FROM "user" u WHERE NOT EXISTS (SELECT 1 FROM "membership" m WHERE m."member_id" = u."id")) >= 2;
