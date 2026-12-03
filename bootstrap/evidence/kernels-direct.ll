; Generated directly from Dahl
target triple = "x86_64-unknown-windows-gnu"

declare void @llvm.trap()
declare { i32, i1 } @llvm.sadd.with.overflow.i32(i32, i32)
declare { i32, i1 } @llvm.ssub.with.overflow.i32(i32, i32)
declare { i32, i1 } @llvm.smul.with.overflow.i32(i32, i32)
declare { i32, i1 } @llvm.uadd.with.overflow.i32(i32, i32)
declare { i32, i1 } @llvm.usub.with.overflow.i32(i32, i32)
declare { i32, i1 } @llvm.umul.with.overflow.i32(i32, i32)
declare { i64, i1 } @llvm.uadd.with.overflow.i64(i64, i64)
declare { i64, i1 } @llvm.usub.with.overflow.i64(i64, i64)
declare { i64, i1 } @llvm.umul.with.overflow.i64(i64, i64)
declare { i8, i1 } @llvm.uadd.with.overflow.i8(i8, i8)
declare { i8, i1 } @llvm.usub.with.overflow.i8(i8, i8)
declare { i8, i1 } @llvm.umul.with.overflow.i8(i8, i8)
@.dahl.space = private constant [1 x i8] c" "
@.dahl.newline = private constant [1 x i8] c"\0A"
declare void @dahl_native_write(ptr, i64)
declare void @dahl_native_i32(i32)
declare void @dahl_native_unsigned(i64)
declare void @dahl_native_bool(i1)
declare void @dahl_native_f32(float)
declare void @dahl_native_f64(double)
declare i64 @dahl_native_scalar_len(ptr, i64)
declare i1 @dahl_native_text_equal(ptr, i64, ptr, i64)
declare ptr @dahl_native_alloc(i64)
declare void @dahl_native_free(ptr)
declare i1 @dahl_native_utf8_valid(ptr, i64)
declare i1 @dahl_native_string_join(ptr, i64, ptr, i64, ptr, ptr)
declare ptr @dahl_native_reserve(ptr, i64, i64, i64)
declare ptr @dahl_native_require(i64)
declare ptr @dahl_native_thread_start(ptr, ptr, ptr, ptr)
declare ptr @dahl_native_thread_take(ptr)
declare void @dahl_native_threads_close(ptr)
declare ptr @dahl_native_pool_new(i64, i64, i64)
declare void @dahl_native_pool_drop(ptr)
declare void @dahl_native_jobs_open(ptr, i64, ptr)
declare void @dahl_native_jobs_submit(ptr, ptr, ptr, i64)
declare void @dahl_native_jobs_close(ptr)
declare void @dahl_native_lock_init(ptr)
declare void @dahl_native_lock(ptr)
declare void @dahl_native_unlock(ptr)
declare ptr @dahl_native_task_start(ptr, ptr, ptr, ptr)
declare ptr @dahl_native_task_take(ptr)
declare void @dahl_native_tasks_close(ptr)
declare void @dahl_native_run(ptr, ptr)
declare i8 @dahl_native_sleep(i32)


%type.1002 = type { i32, [1 x i8] }
%payload.1002.0 = type {  }
%payload.1002.1 = type { i8 }
define i32 @dahl_m0_integerMix(i32 %arg0, i32 %arg1) {
b0:
  %s0 = alloca i32
  %s1 = alloca i32
  store i32 %arg0, ptr %s0
  store i32 %arg1, ptr %s1
  %v1 = load i32, ptr %s0
  %v2 = add i32 0, 1664525
  %v3 = mul i32 %v1, %v2
  %v4 = load i32, ptr %s1
  %v5 = add i32 %v3, %v4
  ret i32 %v5
trap:
  call void @llvm.trap()
  unreachable
}

define i32 @dahl_m0_healthAfterHit(i32 %arg0, i32 %arg1) {
b0:
  %s0 = alloca i32
  %s1 = alloca i32
  store i32 %arg0, ptr %s0
  store i32 %arg1, ptr %s1
  %v1 = load i32, ptr %s1
  %v2 = load i32, ptr %s0
  %v3 = icmp uge i32 %v1, %v2
  br i1 %v3, label %b4, label %b5
b4:
  %v7 = add i32 0, 0
  ret i32 %v7
b5:
  br label %b6
b6:
  %v8 = load i32, ptr %s0
  %v9 = load i32, ptr %s1
  %v10 = call { i32, i1 } @llvm.usub.with.overflow.i32(i32 %v8, i32 %v9)
  %v11 = extractvalue { i32, i1 } %v10, 1
  br i1 %v11, label %trap, label %b12
b12:
  %v13 = extractvalue { i32, i1 } %v10, 0
  ret i32 %v13
trap:
  call void @llvm.trap()
  unreachable
}

define i32 @dahl_m0_readCell(ptr %arg0, i64 %len0, i64 %arg1) {
b0:
  %s0 = alloca { ptr, i64 }
  %s1 = alloca i64
  %v1 = insertvalue { ptr, i64 } poison, ptr %arg0, 0
  %v2 = insertvalue { ptr, i64 } %v1, i64 %len0, 1
  store { ptr, i64 } %v2, ptr %s0
  store i64 %arg1, ptr %s1
  %v3 = load { ptr, i64 }, ptr %s0
  %v4 = load i64, ptr %s1
  %v5 = extractvalue { ptr, i64 } %v3, 1
  %v6 = icmp uge i64 %v4, %v5
  br i1 %v6, label %trap, label %b7
b7:
  %v8 = extractvalue { ptr, i64 } %v3, 0
  %v9 = getelementptr inbounds i32, ptr %v8, i64 %v4
  %v10 = load i32, ptr %v9
  ret i32 %v10
trap:
  call void @llvm.trap()
  unreachable
}

define i32 @dahl_m0_sumWrap(ptr %arg0, i64 %len0) {
b0:
  %s0 = alloca { ptr, i64 }
  %s1 = alloca i32
  %s2 = alloca i64
  %v1 = insertvalue { ptr, i64 } poison, ptr %arg0, 0
  %v2 = insertvalue { ptr, i64 } %v1, i64 %len0, 1
  store { ptr, i64 } %v2, ptr %s0
  %v3 = add i32 0, 0
  store i32 %v3, ptr %s1
  %v4 = add i64 0, 0
  store i64 %v4, ptr %s2
  br label %b5
b5:
  %v8 = load i64, ptr %s2
  %v9 = load { ptr, i64 }, ptr %s0
  %v10 = extractvalue { ptr, i64 } %v9, 1
  %v11 = icmp ult i64 %v8, %v10
  br i1 %v11, label %b6, label %b7
b6:
  %v12 = load i32, ptr %s1
  %v13 = load { ptr, i64 }, ptr %s0
  %v14 = load i64, ptr %s2
  %v15 = extractvalue { ptr, i64 } %v13, 1
  %v16 = icmp uge i64 %v14, %v15
  br i1 %v16, label %trap, label %b17
b17:
  %v18 = extractvalue { ptr, i64 } %v13, 0
  %v19 = getelementptr inbounds i32, ptr %v18, i64 %v14
  %v20 = load i32, ptr %v19
  %v21 = add i32 %v12, %v20
  store i32 %v21, ptr %s1
  %v22 = load i64, ptr %s2
  %v23 = add i64 0, 1
  %v24 = add i64 %v22, %v23
  store i64 %v24, ptr %s2
  br label %b5
b7:
  %v25 = load i32, ptr %s1
  ret i32 %v25
trap:
  call void @llvm.trap()
  unreachable
}

define i8 @dahl_m0_translate(ptr %arg0, i64 %len0, float %arg1) {
b0:
  %s0 = alloca { ptr, i64 }
  %s1 = alloca i1
  %s2 = alloca float
  %s3 = alloca i64
  %v1 = or i1 false, true
  store i1 %v1, ptr %s1
  %v2 = insertvalue { ptr, i64 } poison, ptr %arg0, 0
  %v3 = insertvalue { ptr, i64 } %v2, i64 %len0, 1
  store { ptr, i64 } %v3, ptr %s0
  store float %arg1, ptr %s2
  %v4 = add i64 0, 0
  store i64 %v4, ptr %s3
  br label %b5
b5:
  %v8 = load i64, ptr %s3
  %v9 = load { ptr, i64 }, ptr %s0
  %v10 = extractvalue { ptr, i64 } %v9, 1
  %v11 = icmp ult i64 %v8, %v10
  br i1 %v11, label %b6, label %b7
b6:
  %v12 = load { ptr, i64 }, ptr %s0
  %v13 = load i64, ptr %s3
  %v14 = extractvalue { ptr, i64 } %v12, 1
  %v15 = icmp uge i64 %v13, %v14
  br i1 %v15, label %trap, label %b16
b16:
  %v17 = extractvalue { ptr, i64 } %v12, 0
  %v18 = getelementptr inbounds float, ptr %v17, i64 %v13
  %v19 = load float, ptr %v18
  %v20 = load float, ptr %s2
  %v21 = fadd float %v19, %v20
  %v22 = load { ptr, i64 }, ptr %s0
  %v23 = load i64, ptr %s3
  %v24 = extractvalue { ptr, i64 } %v22, 1
  %v25 = icmp uge i64 %v23, %v24
  br i1 %v25, label %trap, label %b26
b26:
  %v27 = extractvalue { ptr, i64 } %v22, 0
  %v28 = getelementptr inbounds float, ptr %v27, i64 %v23
  store float %v21, ptr %v28
  %v29 = load i64, ptr %s3
  %v30 = add i64 0, 1
  %v31 = add i64 %v29, %v30
  store i64 %v31, ptr %s3
  br label %b5
b7:
  ret i8 0
trap:
  call void @llvm.trap()
  unreachable
}

