fn repeat_formula_text(text : String, count : Int) -> String {
  let out = StringBuilder::StringBuilder()
  for _ in 0..<count { out.write_string(text) }
  out.to_string()
}

test "formula parser rejects formulas over the length limit" {
  let input = "=" + repeat_formula_text("1+", 4096) + "1"
  let _ = @core.parse_formula(input) catch { error =>
    {
      assert_eq(error, @core.ParseError::Failure("formula too long", 8192))
      return ()
    }
  }
  fail("overlong formula accepted")
}

test "formula parser rejects deep parentheses with a controlled ParseError" {
  let input = "=" + repeat_formula_text("(", 300) + "1" + repeat_formula_text(")", 300)
  let _ = @core.parse_formula(input) catch { error =>
    {
      match error {
        @core.ParseError::Failure(message, offset) => {
          assert_eq(message, "formula nesting too deep")
          assert_eq(offset, 256)
        }
      }
      return ()
    }
  }
  fail("deep parentheses accepted")
}

test "formula parser rejects long unary chains with a controlled ParseError" {
  let input = "=" + repeat_formula_text("-", 300) + "1"
  let _ = @core.parse_formula(input) catch { error =>
    {
      match error {
        @core.ParseError::Failure(message, offset) => {
          assert_eq(message, "formula nesting too deep")
          assert_eq(offset, 256)
        }
      }
      return ()
    }
  }
  fail("long unary chain accepted")
}

test "formula parser rejects long comparison chains with a controlled ParseError" {
  let input = "=" + repeat_formula_text("1=", 300) + "1"
  let _ = @core.parse_formula(input) catch { error =>
    {
      match error {
        @core.ParseError::Failure(message, _) => assert_eq(message, "formula nesting too deep")
      }
      return ()
    }
  }
  fail("long comparison chain accepted")
}

test "formula parser rejects ASTs over the depth limit" {
  let input = "=" + repeat_formula_text("1+", 299) + "1"
  let _ = @core.parse_formula(input) catch { error =>
    {
      match error {
        @core.ParseError::Failure(message, _) => assert_eq(message, "formula AST too deep")
      }
      return ()
    }
  }
  fail("overdeep formula AST accepted")
}
