CREATE TABLE "live_activity" (
	"activity_id" text PRIMARY KEY NOT NULL,
	"token" text NOT NULL,
	"user_id" text NOT NULL,
	"home_id" text NOT NULL,
	"kind" text NOT NULL,
	"device_id" text NOT NULL,
	"environment" text NOT NULL,
	"shown" jsonb,
	"created_at" timestamp with time zone NOT NULL,
	"updated_at" timestamp with time zone NOT NULL
);
--> statement-breakpoint
ALTER TABLE "live_activity" ADD CONSTRAINT "live_activity_user_id_user_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "live_activity" ADD CONSTRAINT "live_activity_home_id_user_id_fk" FOREIGN KEY ("home_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "live_activity_home_idx" ON "live_activity" USING btree ("home_id");