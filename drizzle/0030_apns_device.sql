CREATE TABLE "apns_device" (
	"token" text PRIMARY KEY NOT NULL,
	"user_id" text NOT NULL,
	"bundle_id" text NOT NULL,
	"environment" text NOT NULL,
	"label" text NOT NULL,
	"created_at" timestamp with time zone NOT NULL
);
--> statement-breakpoint
ALTER TABLE "apns_device" ADD CONSTRAINT "apns_device_user_id_user_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "apns_device_user_idx" ON "apns_device" USING btree ("user_id");