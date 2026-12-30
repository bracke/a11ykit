with Ada.Strings.Unbounded;

--  Integral sliders carried through a toolkit's existing value detail.
--  Each control has an application ID and a revision that changes when the
--  target changes, for example when a timeline begins a different track.
package A11y.Range_Controls is
   type Descriptor is record
      Id, Revision, Minimum, Maximum, Current, Step : Natural := 0;
      Writable : Boolean := False;
   end record;
   type Request is record
      Id, Revision, Value : Natural := 0;
   end record;

   --  @param Item A valid nonnegative range with positive ID and step.
   --  @return Detail value for a slider. The host exposes only its numeric value.
   function Encode (Item : Descriptor) return Ada.Strings.Unbounded.Unbounded_String;
   --  @param Text Toolkit value detail.
   --  @return Validated descriptor, or a zero ID for ordinary text.
   function Decode (Text : Ada.Strings.Unbounded.Unbounded_String) return Descriptor;
   --  @param Item Range from the native snapshot.
   --  @param Value Proposed numeric value.
   --  @return True when accepted for delivery on the application's event thread.
   function Submit (Item : Descriptor; Value : Long_Float) return Boolean;
   --  @param Item Oldest pending change. Check its revision against the live target.
   --  @return False when no request is pending.
   function Take (Item : out Request) return Boolean;
   --  Discard pending changes when stopping the host session.
   procedure Clear;
end A11y.Range_Controls;
