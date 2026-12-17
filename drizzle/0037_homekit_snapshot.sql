CREATE TABLE "dismissed_tile" (
	"user_id" text NOT NULL,
	"home_id" text NOT NULL,
	"tile_id" text NOT NULL,
	"created_at" timestamp with time zone NOT NULL,
	CONSTRAINT "dismissed_tile_user_id_home_id_tile_id_pk" PRIMARY KEY("user_id","home_id","tile_id")
);
--> statement-breakpoint
CREATE TABLE "homekit_snapshot" (
	"home_id" text NOT NULL,
	"camera_id" text NOT NULL,
	"image" "bytea" NOT NULL,
	"taken_at" timestamp with time zone NOT NULL,
	CONSTRAINT "homekit_snapshot_home_id_camera_id_pk" PRIMARY KEY("home_id","camera_id")
);
--> statement-breakpoint
ALTER TABLE "dismissed_tile" ADD CONSTRAINT "dismissed_tile_user_id_user_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "dismissed_tile" ADD CONSTRAINT "dismissed_tile_home_id_user_id_fk" FOREIGN KEY ("home_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "homekit_snapshot" ADD CONSTRAINT "homekit_snapshot_home_id_user_id_fk" FOREIGN KEY ("home_id") REFERENCES "public"."user"("id") ON DELETE cascade ON UPDATE no action;