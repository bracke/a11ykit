with Ada.Strings.Wide_Wide_Unbounded;

--  A node's text as Windows and macOS count it: in UTF-16 code units, where
--  a11ykit counts characters (code points). The text a screen reader reads
--  there, cut to what one reply can carry, and offsets turned between the
--  two counts.
package A11y.UTF16_Text is

   --  The node's text, at most Max_Bytes long in UTF-8, cut before the
   --  character that would not fit.
   --
   --  @param Content The node's text.
   --  @param Max_Bytes The most bytes a reply carries.
   --  @return The text, encoded in UTF-8.
   function UTF8_Prefix
     (Content   : Ada.Strings.Wide_Wide_Unbounded.Unbounded_Wide_Wide_String;
      Max_Bytes : Natural)
      return String;

   --  Where the character at Offset starts, in UTF-16 code units; past the
   --  end, the text's length in code units.
   --
   --  @param Content The node's text.
   --  @param Offset A character offset.
   --  @return The same place, in code units.
   function To_UTF16
     (Content : Ada.Strings.Wide_Wide_Unbounded.Unbounded_Wide_Wide_String;
      Offset  : Natural)
      return Natural;

   --  The character Offset, in UTF-16 code units, falls in: the second half
   --  of a surrogate pair is in the character the pair makes. Past the end,
   --  the text's length in characters.
   --
   --  @param Content The node's text.
   --  @param Offset An offset in code units.
   --  @return The same place, in characters.
   function From_UTF16
     (Content : Ada.Strings.Wide_Wide_Unbounded.Unbounded_Wide_Wide_String;
      Offset  : Natural)
      return Natural;

end A11y.UTF16_Text;
