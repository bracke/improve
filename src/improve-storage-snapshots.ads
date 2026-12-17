with Ada.Finalization;
private with Ada.Strings.Unbounded;

--  Producer-owned quiescence over existing remediation state.
package Improve.Storage.Snapshots is
   --  This noncopyable guard retains the existing database's shared process lock.
   Contract_Version : constant Positive := 1;
   --  Version of the state-snapshot contract.

   Refused : exception;
   --  Identity, schema or unresolved external publication cannot establish quiescence.

   type Guard is new Ada.Finalization.Limited_Controlled with private;
   --  Scope-bound read-only hold; finalization releases the owner process lock.

   function Hold (Path, Expected_Identity : String) return Guard;
   --  Hold existing owner state read-only and refuse unresolved publication intent.
   --  @param Path Existing Improve database; no creation, migration or recovery is allowed.
   --  @param Expected_Identity Exact previously discovered persistent UUID; empty identities are refused.
   --  @return Live guard excluding writable opens while permitting independent readers.
   --  @exception Refused Identity/schema mismatch or unresolved external publication.
   --  @exception Dependency_Error Missing state, incompatible storage or an active writer.
   --  @exception Data_Error Invalid persisted state or failed database validation.

   function Ready (Item : Guard) return Boolean;
   --  Inspect the validated owner's retained read-only hold.
   --  @param Item Producer guard.
   --  @return True only while its validated read-only database remains open.

   function Identity (Item : Guard) return String;
   --  Inspect the authoritative persistent UUID.
   --  @param Item Producer guard.
   --  @return UUID while ready, otherwise empty.

   function Schema_Version (Item : Guard) return Natural;
   --  Inspect the validated owner schema.
   --  @param Item Producer guard.
   --  @return Schema version while ready, otherwise zero.

   function Generation (Item : Guard) return Natural;
   --  Inspect the commit generation observed by the held database.
   --  @param Item Producer guard.
   --  @return Owner commit generation while ready, otherwise zero.

   function Snapshot_Identity (Item : Guard) return String;
   --  Inspect the owner UUID and commit-generation identity; this is not a content SHA-256 digest.
   --  @param Item Producer guard.
   --  @return Opaque owner snapshot identity while ready, otherwise empty.

   function Location (Item : Guard) return String;
   --  Inspect the absolute carrier path bound to the hold.
   --  @param Item Producer guard.
   --  @return Absolute carrier path while ready, otherwise empty.

   procedure Release (Item : in out Guard);
   --  Idempotently discard the descriptor and release its process hold without changing owner state.
   --  @param Item Guard to release.

private
   type Guard is new Ada.Finalization.Limited_Controlled with record
      Holder : Store;
      Path : Ada.Strings.Unbounded.Unbounded_String;
      Valid : Boolean := False;
   end record;
   overriding procedure Finalize (Item : in out Guard);
   --  Release the process hold during ordinary scope exit and failed acquisition unwinding.
   --  @param Item Guard being finalized.
end Improve.Storage.Snapshots;
