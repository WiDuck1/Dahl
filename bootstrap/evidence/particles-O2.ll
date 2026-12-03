; ModuleID = 'particles.dahl'
source_filename = "particles.dahl"
target datalayout = "e-m:w-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128"
target triple = "x86_64-unknown-windows-gnu"

%type.1003 = type { float, float }

declare ptr @dahl_native_alloc(i64) local_unnamed_addr

declare void @dahl_native_free(ptr) local_unnamed_addr

; Function Attrs: nofree norecurse nosync nounwind memory(argmem: readwrite)
define { ptr, i64 } @dahl_m0_advance(ptr %arg0, i64 %len0, %type.1003 %arg1, float %arg2) local_unnamed_addr #0 {
b0:
  %arg1.fca.0.extract = extractvalue %type.1003 %arg1, 0
  %arg1.fca.1.extract = extractvalue %type.1003 %arg1, 1
  %0 = insertelement <2 x float> poison, float %arg1.fca.0.extract, i64 0
  %1 = insertelement <2 x float> %0, float %arg1.fca.1.extract, i64 1
  %2 = insertelement <2 x float> poison, float %arg2, i64 0
  %3 = shufflevector <2 x float> %2, <2 x float> poison, <2 x i32> zeroinitializer
  %4 = fmul <2 x float> %1, %3
  switch i64 %len0, label %vector.ph [
    i64 0, label %b19
    i64 1, label %b18.preheader
  ]

vector.ph:                                        ; preds = %b0
  %n.vec = and i64 %len0, -2
  %5 = shufflevector <2 x float> %4, <2 x float> poison, <4 x i32> <i32 0, i32 1, i32 0, i32 1>
  br label %vector.body

vector.body:                                      ; preds = %vector.body, %vector.ph
  %index = phi i64 [ 0, %vector.ph ], [ %index.next, %vector.body ]
  %6 = getelementptr inbounds %type.1003, ptr %arg0, i64 %index
  %7 = load <4 x float>, ptr %6, align 4
  %interleaved.vec = fadd <4 x float> %5, %7
  store <4 x float> %interleaved.vec, ptr %6, align 4
  %index.next = add nuw i64 %index, 2
  %8 = icmp eq i64 %index.next, %n.vec
  br i1 %8, label %middle.block, label %vector.body, !llvm.loop !0

middle.block:                                     ; preds = %vector.body
  %cmp.n = icmp eq i64 %len0, %n.vec
  br i1 %cmp.n, label %b19, label %b18.preheader

b18.preheader:                                    ; preds = %b0, %middle.block
  %s6.07.ph = phi i64 [ 0, %b0 ], [ %n.vec, %middle.block ]
  br label %b18

b18:                                              ; preds = %b18.preheader, %b18
  %s6.07 = phi i64 [ %v35, %b18 ], [ %s6.07.ph, %b18.preheader ]
  %v22 = getelementptr inbounds %type.1003, ptr %arg0, i64 %s6.07
  %9 = load <2 x float>, ptr %v22, align 4
  %10 = fadd <2 x float> %4, %9
  store <2 x float> %10, ptr %v22, align 4
  %v35 = add nuw i64 %s6.07, 1
  %exitcond.not = icmp eq i64 %v35, %len0
  br i1 %exitcond.not, label %b19, label %b18, !llvm.loop !3

b19:                                              ; preds = %b18, %middle.block, %b0
  %v2 = insertvalue { ptr, i64 } poison, ptr %arg0, 0
  %v3 = insertvalue { ptr, i64 } %v2, i64 %len0, 1
  ret { ptr, i64 } %v3
}

define range(i32 0, 5) i32 @dahl_program_main() local_unnamed_addr {
b0:
  %v9 = tail call ptr @dahl_native_alloc(i64 8)
  %v10.not = icmp eq ptr %v9, null
  br i1 %v10.not, label %common.ret, label %b16.preheader

b16.preheader:                                    ; preds = %b0
  store i64 0, ptr %v9, align 4
  tail call void @dahl_native_free(ptr nonnull %v9)
  %v24.i = tail call ptr @dahl_native_alloc(i64 4)
  %v25.not.i = icmp eq ptr %v24.i, null
  br i1 %v25.not.i, label %dahl_m0_balance.exit, label %b44.i

b44.i:                                            ; preds = %b16.preheader
  store i32 0, ptr %v24.i, align 4
  tail call void @dahl_native_free(ptr nonnull %v24.i)
  br label %dahl_m0_balance.exit

dahl_m0_balance.exit:                             ; preds = %b16.preheader, %b44.i
  %v55 = tail call ptr @dahl_native_alloc(i64 8)
  %v56.not = icmp eq ptr %v55, null
  br i1 %v56.not, label %common.ret, label %b62.preheader

b62.preheader:                                    ; preds = %dahl_m0_balance.exit
  store i64 0, ptr %v55, align 4
  %v247.i = tail call ptr @dahl_native_alloc(i64 4)
  %v25.not8.i = icmp eq ptr %v247.i, null
  br i1 %v25.not8.i, label %dahl_m0_balance.exit2, label %b54.i

common.ret:                                       ; preds = %b83.i, %dahl_m0_balance.exit2, %dahl_m0_balance.exit, %b0
  %common.ret.op = phi i32 [ 3, %b0 ], [ 4, %dahl_m0_balance.exit ], [ 0, %b83.i ], [ 1, %dahl_m0_balance.exit2 ]
  ret i32 %common.ret.op

b54.i:                                            ; preds = %b62.preheader
  store i32 0, ptr %v247.i, align 4
  tail call void @dahl_native_free(ptr nonnull %v55)
  br label %dahl_m0_balance.exit2

dahl_m0_balance.exit2:                            ; preds = %b62.preheader, %b54.i
  %arg1.sink.i = phi ptr [ %v247.i, %b54.i ], [ %v55, %b62.preheader ]
  tail call void @dahl_native_free(ptr nonnull %arg1.sink.i)
  %v12.i = tail call ptr @dahl_native_alloc(i64 136)
  %v13.not.i = icmp eq ptr %v12.i, null
  br i1 %v13.not.i, label %common.ret, label %b83.i

b83.i:                                            ; preds = %dahl_m0_balance.exit2
  %v23.2.i = getelementptr inbounds nuw i8, ptr %v12.i, i64 16
  %v23.4.i = getelementptr inbounds nuw i8, ptr %v12.i, i64 32
  %v23.6.i = getelementptr inbounds nuw i8, ptr %v12.i, i64 48
  %v23.8.i = getelementptr inbounds nuw i8, ptr %v12.i, i64 64
  %v23.10.i = getelementptr inbounds nuw i8, ptr %v12.i, i64 80
  %v23.12.i = getelementptr inbounds nuw i8, ptr %v12.i, i64 96
  %v23.14.i = getelementptr inbounds nuw i8, ptr %v12.i, i64 112
  %v23.16.i = getelementptr inbounds nuw i8, ptr %v12.i, i64 128
  store <4 x float> <float 5.000000e+00, float 2.000000e+00, float 5.000000e+00, float 2.000000e+00>, ptr %v12.i, align 4
  store <4 x float> <float 5.000000e+00, float 2.000000e+00, float 5.000000e+00, float 2.000000e+00>, ptr %v23.2.i, align 4
  store <4 x float> <float 5.000000e+00, float 2.000000e+00, float 5.000000e+00, float 2.000000e+00>, ptr %v23.4.i, align 4
  store <4 x float> <float 5.000000e+00, float 2.000000e+00, float 5.000000e+00, float 2.000000e+00>, ptr %v23.6.i, align 4
  store <4 x float> <float 5.000000e+00, float 2.000000e+00, float 5.000000e+00, float 2.000000e+00>, ptr %v23.8.i, align 4
  store <4 x float> <float 5.000000e+00, float 2.000000e+00, float 5.000000e+00, float 2.000000e+00>, ptr %v23.10.i, align 4
  store <4 x float> <float 5.000000e+00, float 2.000000e+00, float 5.000000e+00, float 2.000000e+00>, ptr %v23.12.i, align 4
  store <4 x float> <float 5.000000e+00, float 2.000000e+00, float 5.000000e+00, float 2.000000e+00>, ptr %v23.14.i, align 4
  store <2 x float> <float 5.000000e+00, float 2.000000e+00>, ptr %v23.16.i, align 4
  tail call void @dahl_native_free(ptr nonnull %v12.i)
  br label %common.ret
}

attributes #0 = { nofree norecurse nosync nounwind memory(argmem: readwrite) }

!0 = distinct !{!0, !1, !2}
!1 = !{!"llvm.loop.isvectorized", i32 1}
!2 = !{!"llvm.loop.unroll.runtime.disable"}
!3 = distinct !{!3, !2, !1}
