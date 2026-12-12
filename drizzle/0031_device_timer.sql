CREATE TABLE "device_timer" (
	"user_id" text NOT NULL,
	"device_id" text NOT NULL,
	"timer_id" text NOT NULL,
	CONSTRAINT "device_timer_user_id_device_id_pk" PRIMARY KEY("user_id","device_id")
);
--> statement-breakpoint
ALTER TABLE "device_timer" ADD CONSTRAINT "device_timer_user_id_user_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;