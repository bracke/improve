with Ada.Directories;
with Ada.Strings.Fixed;

package body Improve.Storage.Snapshots is
   use Ada.Strings.Unbounded;

   function Ready (Item : Guard) return Boolean is
     (Item.Valid and then Item.Holder.Opened and then not Item.Holder.Writable
      and then Database.Is_Open (Item.Holder.DB) and then Database.Is_Read_Only (Item.Holder.DB));

   function Identity (Item : Guard) return String is
     (if Ready (Item) then Storage.Identity (Item.Holder) else "");

   function Schema_Version (Item : Guard) return Natural is
     (if Ready (Item) then Item.Holder.Schema_Version else 0);

   function Generation (Item : Guard) return Natural is
     (if Ready (Item) then Database.Commit_Version (Item.Holder.DB) else 0);

   function Snapshot_Identity (Item : Guard) return String is
     (if Ready (Item) then
        "improve-state-v1:" & Identity (Item) & ":"
        & Ada.Strings.Fixed.Trim (Natural'Image (Generation (Item)), Ada.Strings.Both)
      else "");

   function Location (Item : Guard) return String is
     (if Ready (Item) then To_String (Item.Path) else "");

   procedure Release (Item : in out Guard) is
   begin
      Item.Valid := False;
      Item.Path := Null_Unbounded_String;
      Close (Item.Holder);
   end Release;

   overriding procedure Finalize (Item : in out Guard) is
   begin
      Release (Item);
   end Finalize;

   function Hold (Path, Expected_Identity : String) return Guard is
   begin
      if Expected_Identity = "" then raise Refused with "snapshot requires an existing owner UUID"; end if;
      return Item : Guard do
         Open (Item.Holder, Path, Writable => False);
         if Item.Holder.Schema_Version /= Current_Schema_Version
           or else Storage.Identity (Item.Holder) /= Expected_Identity
         then
            raise Refused with "snapshot requires the exact supported owner identity and schema";
         end if;
         if not Pending_Publications (Item.Holder, Maximum => 1).Is_Empty then
            raise Refused with "snapshot refuses unresolved external publication intent";
         end if;
         Item.Path := To_Unbounded_String (Ada.Directories.Full_Name (Path));
         Item.Valid := True;
      end return;
   end Hold;
end Improve.Storage.Snapshots;
