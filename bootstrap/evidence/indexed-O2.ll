; ModuleID = 'indexed.dahl'
source_filename = "indexed.dahl"
target datalayout = "e-m:w-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128"
target triple = "x86_64-unknown-windows-gnu"

; Function Attrs: cold noreturn nounwind memory(inaccessiblemem: write)
declare void @llvm.trap() #0

; Function Attrs: mustprogress nocallback nofree nosync nounwind speculatable willreturn memory(none)
declare { i32, i1 } @llvm.uadd.with.overflow.i32(i32, i32) #1

declare ptr @dahl_native_alloc(i64) local_unnamed_addr

declare void @dahl_native_free(ptr) local_unnamed_addr

; Function Attrs: nounwind memory(argmem: readwrite, inaccessiblemem: write)
define { ptr, i64 } @dahl_m0_creditDestination(ptr %arg0, i64 %len0, i64 %arg1, i64 %arg2) local_unnamed_addr #2 {
b0:
  %v15.not = icmp uge i64 %arg1, %len0
  %v34.not6 = icmp eq i64 %arg2, 0
  %or.cond = select i1 %v15.not, i1 true, i1 %v34.not6
  br i1 %or.cond, label %b24, label %b30.lr.ph

b30.lr.ph:                                        ; preds = %b0
  %v38 = getelementptr inbounds i32, ptr %arg0, i64 %arg1
  %v38.promoted = load i32, ptr %v38, align 4
  br label %b30

b30:                                              ; preds = %b30.lr.ph, %b43
  %v448 = phi i32 [ %v38.promoted, %b30.lr.ph ], [ %v44, %b43 ]
  %s10.07 = phi i64 [ %arg2, %b30.lr.ph ], [ %v54, %b43 ]
  %v41 = tail call { i32, i1 } @llvm.uadd.with.overflow.i32(i32 %v448, i32 1)
  %v42 = extractvalue { i32, i1 } %v41, 1
  br i1 %v42, label %trap, label %b43

b43:                                              ; preds = %b30
  %v44 = extractvalue { i32, i1 } %v41, 0
  store i32 %v44, ptr %v38, align 4
  %v54 = add i64 %s10.07, -1
  %v34.not = icmp eq i64 %v54, 0
  br i1 %v34.not, label %b24, label %b30

b24:                                              ; preds = %b43, %b0
  %v2 = insertvalue { ptr, i64 } poison, ptr %arg0, 0
  %v3 = insertvalue { ptr, i64 } %v2, i64 %len0, 1
  ret { ptr, i64 } %v3

trap:                                             ; preds = %b30
  tail call void @llvm.trap()
  unreachable
}

define range(i32 0, 2) i32 @dahl_program_main() local_unnamed_addr {
b0:
  %v9 = tail call ptr @dahl_native_alloc(i64 12)
  %v10.not = icmp eq ptr %v9, null
  br i1 %v10.not, label %common.ret, label %b102

common.ret:                                       ; preds = %b0, %b102
  %common.ret.op = phi i32 [ 0, %b102 ], [ 1, %b0 ]
  ret i32 %common.ret.op

b102:                                             ; preds = %b0
  store i64 0, ptr %v9, align 4
  %v38.i = getelementptr inbounds nuw i8, ptr %v9, i64 8
  store i32 11, ptr %v38.i, align 4
  tail call void @dahl_native_free(ptr nonnull %v9)
  br label %common.ret
}

attributes #0 = { cold noreturn nounwind memory(inaccessiblemem: write) }
attributes #1 = { mustprogress nocallback nofree nosync nounwind speculatable willreturn memory(none) }
attributes #2 = { nounwind memory(argmem: readwrite, inaccessiblemem: write) }
