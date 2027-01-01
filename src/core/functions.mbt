pub(all) struct FunctionArg {
  values : Array[CellValue]
  rows : Int
  cols : Int
} derive(Debug)

pub(all) struct FunctionSpec {
  name : String
  min_args : Int
  max_args : Int
  eval : (Array[FunctionArg]) -> CellValue
} derive(Debug)

fn checked_number(value : Double) -> CellValue raise SpreadsheetError {
  if !finite(value) { raise Num }
  Number(value)
}

fn safe(eval : (() -> CellValue raise SpreadsheetError)) -> CellValue {
  eval() catch { error => Error(error) }
}

fn scalar(args : Array[FunctionArg], index : Int) -> CellValue {
  if index >= args.length() || args[index].values.length() == 0 { return Blank }
  args[index].values[0]
}

fn number(args : Array[FunctionArg], index : Int) -> Double raise SpreadsheetError {
  scalar(args, index).to_number()
}

fn text(args : Array[FunctionArg], index : Int) -> String {
  scalar(args, index).to_text()
}

fn numbers(args : Array[FunctionArg]) -> Array[Double] raise SpreadsheetError {
  let out : Array[Double] = []
  for group in args {
    for value in group.values {
      match value {
        Blank => ()
        Text(_) => ()
        Bool(_) => ()
        Number(number) => out.push(number)
        Error(error) => raise error
      }
    }
  }
  out
}

fn fn_sum(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError {
    let mut total = 0.0
    for value in numbers(args) { total += value }
    checked_number(total)
  })
}

fn fn_average(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError {
    let values = numbers(args)
    if values.length() == 0 { raise Div0 }
    let mut total = 0.0
    for value in values { total += value }
    checked_number(total / values.length().to_double())
  })
}

fn fn_min(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError {
    let values = numbers(args)
    if values.length() == 0 { return Number(0.0) }
    let mut result = values[0]
    for value in values { if value < result { result = value } }
    checked_number(result)
  })
}

fn fn_max(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError {
    let values = numbers(args)
    if values.length() == 0 { return Number(0.0) }
    let mut result = values[0]
    for value in values { if value > result { result = value } }
    checked_number(result)
  })
}

fn fn_count(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError { Number(numbers(args).length().to_double()) })
}

fn fn_counta(args : Array[FunctionArg]) -> CellValue {
  let mut count = 0
  for group in args {
    for value in group.values {
      match value { Blank => (); _ => count += 1 }
    }
  }
  Number(count.to_double())
}

fn fn_countblank(args : Array[FunctionArg]) -> CellValue {
  let mut count = 0
  for group in args {
    for value in group.values { match value { Blank => count += 1; _ => () } }
  }
  Number(count.to_double())
}

fn fn_if(args : Array[FunctionArg]) -> CellValue {
  if args.length() < 2 { return Error(Value) }
  safe(fn() -> CellValue raise SpreadsheetError {
    match scalar(args, 0).to_bool() {
      true => if args.length() >= 2 { scalar(args, 1) } else { Bool(true) }
      false => if args.length() >= 3 { scalar(args, 2) } else { Bool(false) }
    }
  })
}

fn fn_iferror(args : Array[FunctionArg]) -> CellValue {
  if args.length() < 2 { return Error(Value) }
  let value = scalar(args, 0)
  if value.is_error() { scalar(args, 1) } else { value }
}

fn fn_and(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError {
    for group in args {
      for value in group.values {
        if !value.to_bool() { return Bool(false) }
      }
    }
    Bool(true)
  })
}

fn fn_or(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError {
    for group in args {
      for value in group.values {
        if value.to_bool() { return Bool(true) }
      }
    }
    Bool(false)
  })
}

fn fn_not(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError { Bool(!scalar(args, 0).to_bool()) })
}

fn fn_abs(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError { checked_number(number(args, 0).abs()) })
}

fn fn_sqrt(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError {
    let value = number(args, 0)
    if value < 0 { raise Num }
    checked_number(@math.pow(value, 0.5))
  })
}

fn fn_pow(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError { checked_number(@math.pow(number(args, 0), number(args, 1))) })
}

fn fn_mod(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError {
    let divisor = number(args, 1)
    if divisor == 0 { raise Div0 }
    checked_number(number(args, 0) % divisor)
  })
}

fn fn_int(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError { checked_number(@math.floor(number(args, 0))) })
}

fn fn_trunc(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError {
    let value = number(args, 0)
    let digits = if args.length() >= 2 { number(args, 1) } else { 0.0 }
    let factor = @math.pow(10.0, digits)
    checked_number(@math.trunc(value * factor) / factor)
  })
}

fn fn_round(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError {
    let value = number(args, 0)
    let digits = if args.length() >= 2 { number(args, 1) } else { 0.0 }
    let factor = @math.pow(10.0, digits)
    checked_number(@math.round(value * factor) / factor)
  })
}

fn fn_left(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError {
    let value = text(args, 0)
    let count = if args.length() >= 2 { number(args, 1) } else { 1.0 }
    if count < 0 { raise Value }
    Text(chars_to_string(value.to_array()[0:count.to_int().min(value.to_array().length())]))
  })
}

fn fn_right(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError {
    let chars = text(args, 0).to_array()
    let count = if args.length() >= 2 { number(args, 1) } else { 1.0 }
    if count < 0 { raise Value }
    let size = count.to_int().min(chars.length())
    Text(chars_to_string(chars[chars.length() - size:]))
  })
}

fn fn_mid(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError {
    let chars = text(args, 0).to_array()
    let start = number(args, 1)
    let count = number(args, 2)
    if start < 1 || count < 0 { raise Value }
    let from = (start.to_int() - 1).min(chars.length())
    Text(chars_to_string(chars[from:from + count.to_int().min(chars.length() - from)]))
  })
}

fn fn_len(args : Array[FunctionArg]) -> CellValue {
  Number(text(args, 0).to_array().length().to_double())
}

fn fn_upper(args : Array[FunctionArg]) -> CellValue { Text(text(args, 0).to_upper()) }
fn fn_lower(args : Array[FunctionArg]) -> CellValue { Text(text(args, 0).to_lower()) }
fn fn_trim(args : Array[FunctionArg]) -> CellValue { Text(text(args, 0).trim().to_owned()) }

fn fn_concat(args : Array[FunctionArg]) -> CellValue {
  let out = StringBuilder::StringBuilder()
  for group in args {
    for value in group.values { out.write_string(value.to_text()) }
  }
  Text(out.to_string())
}

fn fn_exact(args : Array[FunctionArg]) -> CellValue {
  Bool(text(args, 0) == text(args, 1))
}

fn fn_value(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError { Number(number(args, 0)) })
}

fn fn_pi(_args : Array[FunctionArg]) -> CellValue { Number(@math.PI) }
fn fn_true(_args : Array[FunctionArg]) -> CellValue { Bool(true) }
fn fn_false(_args : Array[FunctionArg]) -> CellValue { Bool(false) }

fn fn_isnumber(args : Array[FunctionArg]) -> CellValue {
  match scalar(args, 0) { Number(_) => Bool(true); _ => Bool(false) }
}
fn fn_istext(args : Array[FunctionArg]) -> CellValue {
  match scalar(args, 0) { Text(_) => Bool(true); _ => Bool(false) }
}
fn fn_isblank(args : Array[FunctionArg]) -> CellValue {
  match scalar(args, 0) { Blank => Bool(true); _ => Bool(false) }
}
fn fn_iserror(args : Array[FunctionArg]) -> CellValue { Bool(scalar(args, 0).is_error()) }
fn fn_isna(args : Array[FunctionArg]) -> CellValue {
  match scalar(args, 0) { Error(NA) => Bool(true); _ => Bool(false) }
}
fn fn_iseven(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError { Bool(@math.trunc(number(args, 0)) % 2.0 == 0.0) })
}
fn fn_isodd(args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError { Bool(@math.trunc(number(args, 0)) % 2.0 != 0.0) })
}

let function_specs : Array[FunctionSpec] = [
  { name: "SUM", min_args: 1, max_args: -1, eval: fn_sum },
  { name: "AVERAGE", min_args: 1, max_args: -1, eval: fn_average },
  { name: "MIN", min_args: 1, max_args: -1, eval: fn_min },
  { name: "MAX", min_args: 1, max_args: -1, eval: fn_max },
  { name: "COUNT", min_args: 1, max_args: -1, eval: fn_count },
  { name: "COUNTA", min_args: 1, max_args: -1, eval: fn_counta },
  { name: "COUNTBLANK", min_args: 1, max_args: -1, eval: fn_countblank },
  { name: "IF", min_args: 2, max_args: 3, eval: fn_if },
  { name: "IFERROR", min_args: 2, max_args: 2, eval: fn_iferror },
  { name: "AND", min_args: 1, max_args: -1, eval: fn_and },
  { name: "OR", min_args: 1, max_args: -1, eval: fn_or },
  { name: "NOT", min_args: 1, max_args: 1, eval: fn_not },
  { name: "ABS", min_args: 1, max_args: 1, eval: fn_abs },
  { name: "SQRT", min_args: 1, max_args: 1, eval: fn_sqrt },
  { name: "POW", min_args: 2, max_args: 2, eval: fn_pow },
  { name: "MOD", min_args: 2, max_args: 2, eval: fn_mod },
  { name: "INT", min_args: 1, max_args: 1, eval: fn_int },
  { name: "TRUNC", min_args: 1, max_args: 2, eval: fn_trunc },
  { name: "ROUND", min_args: 1, max_args: 2, eval: fn_round },
  { name: "LEFT", min_args: 1, max_args: 2, eval: fn_left },
  { name: "RIGHT", min_args: 1, max_args: 2, eval: fn_right },
  { name: "MID", min_args: 3, max_args: 3, eval: fn_mid },
  { name: "LEN", min_args: 1, max_args: 1, eval: fn_len },
  { name: "UPPER", min_args: 1, max_args: 1, eval: fn_upper },
  { name: "LOWER", min_args: 1, max_args: 1, eval: fn_lower },
  { name: "TRIM", min_args: 1, max_args: 1, eval: fn_trim },
  { name: "CONCAT", min_args: 1, max_args: -1, eval: fn_concat },
  { name: "EXACT", min_args: 2, max_args: 2, eval: fn_exact },
  { name: "VALUE", min_args: 1, max_args: 1, eval: fn_value },
  { name: "PI", min_args: 0, max_args: 0, eval: fn_pi },
  { name: "TRUE", min_args: 0, max_args: 0, eval: fn_true },
  { name: "FALSE", min_args: 0, max_args: 0, eval: fn_false },
  { name: "ISNUMBER", min_args: 1, max_args: 1, eval: fn_isnumber },
  { name: "ISTEXT", min_args: 1, max_args: 1, eval: fn_istext },
  { name: "ISBLANK", min_args: 1, max_args: 1, eval: fn_isblank },
  { name: "ISERROR", min_args: 1, max_args: 1, eval: fn_iserror },
  { name: "ISNA", min_args: 1, max_args: 1, eval: fn_isna },
  { name: "ISEVEN", min_args: 1, max_args: 1, eval: fn_iseven },
  { name: "ISODD", min_args: 1, max_args: 1, eval: fn_isodd },
]

pub fn registry() -> @hashmap.HashMap[String, FunctionSpec] {
  let map : @hashmap.HashMap[String, FunctionSpec] = @hashmap.HashMap([])
  for spec in function_specs { map.set(spec.name, spec) }
  for spec in extended_function_specs() { map.set(spec.name, spec) }
  map
}

pub extend FunctionArg with @debug.Debug::{to_repr}
pub extend FunctionSpec with @debug.Debug::{to_repr}
