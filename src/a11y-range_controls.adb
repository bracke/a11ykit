package body A11y.Range_Controls is
   use Ada.Strings.Unbounded;
   Prefix : constant String := "a11y-range/1";
   function Valid (D : Descriptor) return Boolean is
     (D.Id > 0 and then D.Step > 0 and then D.Current in D.Minimum .. D.Maximum);

   function Encode (Item : Descriptor) return Unbounded_String is
   begin
      if not Valid (Item) then
         raise Constraint_Error;
      end if;
      return To_Unbounded_String
        (Prefix & Item.Id'Image & Item.Revision'Image & Item.Minimum'Image & Item.Maximum'Image &
         Item.Current'Image & Item.Step'Image & Boolean'Pos (Item.Writable)'Image);
   end Encode;

   function Decode (Text : Unbounded_String) return Descriptor is
      Pos : Positive := Prefix'Length + 1;
      function Number return Natural is
         Start : constant Positive := Pos + 1;
      begin
         Pos := Start;
         while Pos <= Length (Text) and then Element (Text, Pos) in '0' .. '9' loop
            Pos := Pos + 1;
         end loop;
         return Natural'Value (Slice (Text, Start, Pos - 1));
      end Number;
      D : Descriptor;
   begin
      if Length (Text) not in Prefix'Length + 14 .. 96 or else Slice (Text, 1, Prefix'Length) /= Prefix then
         return (others => <>);
      end if;
      D.Id := Number;
      D.Revision := Number;
      D.Minimum := Number;
      D.Maximum := Number;
      D.Current := Number;
      D.Step := Number;
      D.Writable := Number = 1;
      return (if Valid (D) and then Encode (D) = Text then D else (others => <>));
   exception
      when Constraint_Error => return (others => <>);
   end Decode;

   type Buffer is array (1 .. 128) of Request;
   protected Pending is
      procedure Put (Item : Request; Accepted : out Boolean);
      procedure Get (Item : out Request);
      procedure Reset;
   private
      Items : Buffer;
      Count : Natural := 0;
   end Pending;

   protected body Pending is
      procedure Put (Item : Request; Accepted : out Boolean) is
      begin
         if Count > 0 and then Items (Count).Id = Item.Id and then Items (Count).Revision = Item.Revision then
            Items (Count) := Item;
            Accepted := True;
         else
            Accepted := Count < Items'Last;
            if Accepted then
               Count := Count + 1;
               Items (Count) := Item;
            end if;
         end if;
      end Put;
      procedure Get (Item : out Request) is
      begin
         Item := (others => <>);
         if Count > 0 then
            Item := Items (1);
            Items (1 .. Count - 1) := Items (2 .. Count);
            Count := Count - 1;
         end if;
      end Get;
      procedure Reset is
      begin
         Count := 0;
      end Reset;
   end Pending;

   function Submit (Item : Descriptor; Value : Long_Float) return Boolean is
      Accepted : Boolean;
   begin
      if not Valid (Item) or else not Item.Writable
        or else not (Value >= Long_Float (Item.Minimum) and then Value <= Long_Float (Item.Maximum))
      then
         return False;
      end if;
      declare
         Target : constant Natural := Natural (Value);
      begin
         if Long_Float (Target) /= Value or else (Target - Item.Minimum) mod Item.Step /= 0 then
            return False;
         end if;
         Pending.Put ((Item.Id, Item.Revision, Target), Accepted);
         return Accepted;
      end;
   end Submit;
   function Take (Item : out Request) return Boolean is
   begin
      Pending.Get (Item);
      return Item.Id > 0;
   end Take;
   procedure Clear is
   begin
      Pending.Reset;
   end Clear;
end A11y.Range_Controls;
