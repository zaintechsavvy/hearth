CREATE TABLE "removed_integration" (
	"id" text PRIMARY KEY NOT NULL,
	"home_id" text NOT NULL,
	"kind" text NOT NULL,
	"removed_at" timestamp with time zone NOT NULL
);
--> statement-breakpoint
ALTER TABLE "removed_integration" ADD CONSTRAINT "removed_integration_home_id_user_id_fk" FOREIGN KEY ("home_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "removed_integration_home_idx" ON "removed_integration" USING btree ("home_id");