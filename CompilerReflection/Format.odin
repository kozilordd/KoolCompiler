package CompilerReflection

Key :: distinct string

Element :: struct{Index : u64, Value : Value}
Slice :: struct
{
    ElementType : string,
    Variant : union
    { 
        []Object,
        []Slice,
        []string,
        []i64,
        []u64,
        []Range,
        []Error,
    }
}

Range :: struct
{
    Start, End : u64,
}

Error :: distinct string
Value :: union 
{
    Object,
    Slice,    
    string,
    i64,
    u64,
    Floating,
    Range,
    Error,
}
Floating :: struct
{
    Exponent : i64,
    Fraction : i64,
}
KeyValue :: struct{
    Key : Key,
    Value : Value,
}

Object :: distinct []KeyValue
Union :: distinct KeyValue

print_value :: proc(value : Value) -> string
{
    return ""
}
