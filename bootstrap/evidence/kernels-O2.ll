; ModuleID = 'kernels.dahl'
source_filename = "kernels.dahl"
target datalayout = "e-m:w-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128"
target triple = "x86_64-unknown-windows-gnu"

; Function Attrs: cold noreturn nounwind memory(inaccessiblemem: write)
declare void @llvm.trap() #0

; Function Attrs: mustprogress nofree norecurse nosync nounwind willreturn memory(none)
define i32 @dahl_m0_integerMix(i32 %arg0, i32 %arg1) local_unnamed_addr #1 {
b0:
  %v3 = mul i32 %arg0, 1664525
  %v5 = add i32 %v3, %arg1
  ret i32 %v5
}

; Function Attrs: mustprogress nofree norecurse nosync nounwind willreturn memory(none)
define i32 @dahl_m0_healthAfterHit(i32 %arg0, i32 %arg1) local_unnamed_addr #1 {
b0:
  %spec.select = tail call i32 @llvm.usub.sat.i32(i32 %arg0, i32 %arg1)
  ret i32 %spec.select
}

; Function Attrs: nounwind memory(argmem: read, inaccessiblemem: write)
define i32 @dahl_m0_readCell(ptr nocapture readonly %arg0, i64 %len0, i64 %arg1) local_unnamed_addr #2 {
b0:
  %v6.not = icmp ult i64 %arg1, %len0
  br i1 %v6.not, label %b7, label %trap

b7:                                               ; preds = %b0
  %v9 = getelementptr inbounds i32, ptr %arg0, i64 %arg1
  %v10 = load i32, ptr %v9, align 4
  ret i32 %v10

trap:                                             ; preds = %b0
  tail call void @llvm.trap()
  unreachable
}

; Function Attrs: nofree norecurse nosync nounwind memory(argmem: read)
define i32 @dahl_m0_sumWrap(ptr nocapture readonly %arg0, i64 %len0) local_unnamed_addr #3 {
b0:
  %v115.not = icmp eq i64 %len0, 0
  br i1 %v115.not, label %b7, label %b17.preheader

b17.preheader:                                    ; preds = %b0
  %min.iters.check = icmp ult i64 %len0, 8
  br i1 %min.iters.check, label %b17.preheader10, label %vector.ph

vector.ph:                                        ; preds = %b17.preheader
  %n.vec = and i64 %len0, -8
  br label %vector.body

vector.body:                                      ; preds = %vector.body, %vector.ph
  %index = phi i64 [ 0, %vector.ph ], [ %index.next, %vector.body ]
  %vec.phi = phi <4 x i32> [ zeroinitializer, %vector.ph ], [ %2, %vector.body ]
  %vec.phi8 = phi <4 x i32> [ zeroinitializer, %vector.ph ], [ %3, %vector.body ]
  %0 = getelementptr inbounds i32, ptr %arg0, i64 %index
  %1 = getelementptr inbounds nuw i8, ptr %0, i64 16
  %wide.load = load <4 x i32>, ptr %0, align 4
  %wide.load9 = load <4 x i32>, ptr %1, align 4
  %2 = add <4 x i32> %wide.load, %vec.phi
  %3 = add <4 x i32> %wide.load9, %vec.phi8
  %index.next = add nuw i64 %index, 8
  %4 = icmp eq i64 %index.next, %n.vec
  br i1 %4, label %middle.block, label %vector.body, !llvm.loop !0

middle.block:                                     ; preds = %vector.body
  %bin.rdx = add <4 x i32> %3, %2
  %5 = tail call i32 @llvm.vector.reduce.add.v4i32(<4 x i32> %bin.rdx)
  %cmp.n = icmp eq i64 %len0, %n.vec
  br i1 %cmp.n, label %b7, label %b17.preheader10

b17.preheader10:                                  ; preds = %b17.preheader, %middle.block
  %s2.07.ph = phi i64 [ 0, %b17.preheader ], [ %n.vec, %middle.block ]
  %s1.06.ph = phi i32 [ 0, %b17.preheader ], [ %5, %middle.block ]
  br label %b17

b17:                                              ; preds = %b17.preheader10, %b17
  %s2.07 = phi i64 [ %v24, %b17 ], [ %s2.07.ph, %b17.preheader10 ]
  %s1.06 = phi i32 [ %v21, %b17 ], [ %s1.06.ph, %b17.preheader10 ]
  %v19 = getelementptr inbounds i32, ptr %arg0, i64 %s2.07
  %v20 = load i32, ptr %v19, align 4
  %v21 = add i32 %v20, %s1.06
  %v24 = add nuw i64 %s2.07, 1
  %exitcond.not = icmp eq i64 %v24, %len0
  br i1 %exitcond.not, label %b7, label %b17, !llvm.loop !3

b7:                                               ; preds = %b17, %middle.block, %b0
  %s1.0.lcssa = phi i32 [ 0, %b0 ], [ %5, %middle.block ], [ %v21, %b17 ]
  ret i32 %s1.0.lcssa
}

; Function Attrs: nofree norecurse nosync nounwind memory(argmem: readwrite)
define noundef i8 @dahl_m0_translate(ptr nocapture %arg0, i64 %len0, float %arg1) local_unnamed_addr #4 {
b0:
  %v116.not = icmp eq i64 %len0, 0
  br i1 %v116.not, label %b7, label %b26.preheader

b26.preheader:                                    ; preds = %b0
  %min.iters.check = icmp ult i64 %len0, 8
  br i1 %min.iters.check, label %b26.preheader9, label %vector.ph

vector.ph:                                        ; preds = %b26.preheader
  %n.vec = and i64 %len0, -8
  %broadcast.splatinsert = insertelement <4 x float> poison, float %arg1, i64 0
  %broadcast.splat = shufflevector <4 x float> %broadcast.splatinsert, <4 x float> poison, <4 x i32> zeroinitializer
  br label %vector.body

vector.body:                                      ; preds = %vector.body, %vector.ph
  %index = phi i64 [ 0, %vector.ph ], [ %index.next, %vector.body ]
  %0 = getelementptr inbounds float, ptr %arg0, i64 %index
  %1 = getelementptr inbounds nuw i8, ptr %0, i64 16
  %wide.load = load <4 x float>, ptr %0, align 4
  %wide.load8 = load <4 x float>, ptr %1, align 4
  %2 = fadd <4 x float> %broadcast.splat, %wide.load
  %3 = fadd <4 x float> %broadcast.splat, %wide.load8
  store <4 x float> %2, ptr %0, align 4
  store <4 x float> %3, ptr %1, align 4
  %index.next = add nuw i64 %index, 8
  %4 = icmp eq i64 %index.next, %n.vec
  br i1 %4, label %middle.block, label %vector.body, !llvm.loop !4

middle.block:                                     ; preds = %vector.body
  %cmp.n = icmp eq i64 %len0, %n.vec
  br i1 %cmp.n, label %b7, label %b26.preheader9

b26.preheader9:                                   ; preds = %b26.preheader, %middle.block
  %s3.07.ph = phi i64 [ 0, %b26.preheader ], [ %n.vec, %middle.block ]
  br label %b26

b26:                                              ; preds = %b26.preheader9, %b26
  %s3.07 = phi i64 [ %v31, %b26 ], [ %s3.07.ph, %b26.preheader9 ]
  %v18 = getelementptr inbounds float, ptr %arg0, i64 %s3.07
  %v19 = load float, ptr %v18, align 4
  %v21 = fadd float %arg1, %v19
  store float %v21, ptr %v18, align 4
  %v31 = add nuw i64 %s3.07, 1
  %exitcond.not = icmp eq i64 %v31, %len0
  br i1 %exitcond.not, label %b7, label %b26, !llvm.loop !5

b7:                                               ; preds = %b26, %middle.block, %b0
  ret i8 0
}

; Function Attrs: nocallback nofree nosync nounwind speculatable willreturn memory(none)
declare i32 @llvm.usub.sat.i32(i32, i32) #5

; Function Attrs: nocallback nofree nosync nounwind speculatable willreturn memory(none)
declare i32 @llvm.vector.reduce.add.v4i32(<4 x i32>) #5

attributes #0 = { cold noreturn nounwind memory(inaccessiblemem: write) }
attributes #1 = { mustprogress nofree norecurse nosync nounwind willreturn memory(none) }
attributes #2 = { nounwind memory(argmem: read, inaccessiblemem: write) }
attributes #3 = { nofree norecurse nosync nounwind memory(argmem: read) }
attributes #4 = { nofree norecurse nosync nounwind memory(argmem: readwrite) }
attributes #5 = { nocallback nofree nosync nounwind speculatable willreturn memory(none) }

!0 = distinct !{!0, !1, !2}
!1 = !{!"llvm.loop.isvectorized", i32 1}
!2 = !{!"llvm.loop.unroll.runtime.disable"}
!3 = distinct !{!3, !2, !1}
!4 = distinct !{!4, !1, !2}
!5 = distinct !{!5, !2, !1}
