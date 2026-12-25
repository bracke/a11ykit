with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;

package body A11y.UTF16_Text is

   use Ada.Strings.Wide_Wide_Unbounded;

   --  How many UTF-16 code units, and UTF-8 bytes, a character takes.
   function Units (Item : Wide_Wide_Character) return Natural is
     (if Wide_Wide_Character'Pos (Item) > 16#FFFF# then 2 else 1);

   function Bytes (Item : Wide_Wide_Character) return Natural is
     (case Wide_Wide_Character'Pos (Item) is
         when 0 .. 16#7F#      => 1,
         when 16#80# .. 16#7FF# => 2,
         when 16#800# .. 16#FFFF# => 3,
         when others           => 4);

   function UTF8_Prefix
     (Content   : Unbounded_Wide_Wide_String;
      Max_Bytes : Natural)
      return String
   is
      Text : constant Wide_Wide_String := To_Wide_Wide_String (Content);
      Used : Natural := 0;
      Last : Natural := Text'First - 1;
   begin
      for Index in Text'Range loop
         exit when Used + Bytes (Text (Index)) > Max_Bytes;
         Used := Used + Bytes (Text (Index));
         Last := Index;
      end loop;
      return Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Text (Text'First .. Last));
   end UTF8_Prefix;

   function To_UTF16
     (Content : Unbounded_Wide_Wide_String;
      Offset  : Natural)
      return Natural
   is
      Count : Natural := 0;
   begin
      for Index in 1 .. Natural'Min (Offset, Length (Content)) loop
         Count := Count + Units (Element (Content, Index));
      end loop;
      return Count;
   end To_UTF16;

   function From_UTF16
     (Content : Unbounded_Wide_Wide_String;
      Offset  : Natural)
      return Natural
   is
      Count : Natural := 0;
   begin
      for Index in 1 .. Length (Content) loop
         Count := Count + Units (Element (Content, Index));
         if Count > Offset then
            return Index - 1;
         end if;
      end loop;
      return Length (Content);
   end From_UTF16;

end A11y.UTF16_Text;
