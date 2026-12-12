package Kool

import "base:runtime"
import "core:fmt"
import "core:reflect"
import "core:strings"
import "core:io"
//Allocator :: runtime.Allocator
//Allocator_Error :: runtime.Allocator_Error

SmartArray :: struct(T : typeid, Inline : int) where size_of([dynamic;Inline]T) >= size_of([dynamic]T) {  
   
    Allocator : runtime.Allocator, 
    _variants : union {
        [dynamic; Inline]T,
        [dynamic]T,
    }  
}

SmartArray_make :: proc {
    SmartArray_make_base,
    SmartArray_make_cap,
}
SmartArray_make_base :: proc($T : typeid/SmartArray($E, $N), allocator := context.allocator) -> (T, Allocator_Error)  #optional_allocator_error {
    return SmartArray_make_cap(T, N, allocator)
}

SmartArray_make_cap :: proc($T : typeid/SmartArray($E, $N), cap : int, allocator := context.allocator) ->  (T, Allocator_Error)  #optional_allocator_error {
    arr := T{}
    arr.Allocator = allocator

    if cap > N {
        a, err := make_dynamic_array_len_cap([dynamic]E, 0, cap, allocator)
        arr._variants = a
        return arr, err
    }
    else {
        arr._variants = [dynamic; N]E{}
        return arr, .None
    }
}

SmartArray_delete :: proc(arr : ^SmartArray($E, $N)) -> Allocator_Error {
    switch v in arr._variants {
        case:              return nil
        case [dynamic]E:   return delete(v)
        case [dynamic;N]E: return nil
    }    
}
SmartArray_cap :: proc(arr : SmartArray($E, $N)) -> int {
    switch v in arr._variants {
        case:               return 0
        case [dynamic]E:    return cap(v)
        case [dynamic; N]E: return cap(v)
    }
}

SmartArray_len :: proc(arr : SmartArray($E, $N)) -> int {
    switch v in arr._variants {
        case:               return 0
        case [dynamic]E:    return len(v)
        case [dynamic; N]E: return len(v)
    }
}
SmartArray_is_empty :: proc(arr : SmartArray($E, $N)) -> bool {
    return SmartArray_len == 0
}
SmartArray_slice :: proc(arr : ^SmartArray($E, $N)) -> []E {
    switch &v in arr._variants {
        case:               return nil
        case [dynamic]E:    return v[:]
        case [dynamic; N]E: return v[:]
    }
}

SmartArray_append :: proc(arr : ^SmartArray($E, $N), elem : E) -> (int, runtime.Allocator_Error) {
    switch &v in arr._variants {
        case: 
            if arr.Allocator.procedure == nil do arr.Allocator = context.allocator
            a := [dynamic; N]E{}
            arr._variants = a
            return SmartArray_append(arr, elem)
        case [dynamic]E:   return append(&v, elem)
        case [dynamic;N]E: 
            if append(&v, elem) == 0 {
                a, err := make_dynamic_array_len_cap([dynamic]E, N, N*2, arr.Allocator)
                copy(a[:], v[:])
                n, appErr := append(&a, elem)
                arr._variants = a
                return n, appErr
            }
            else {
                return 1, .None
            }
    }
}