/**
 * @name Call to eval with non-constant argument
 * @description Passing a non-constant value to eval can lead to code injection.
 * @kind problem
 * @problem.severity warning
 * @security-severity 6.1
 * @precision medium
 * @id js/oodles-noodles/eval-call
 * @tags security
 *       external/cwe/cwe-095
 */

import javascript

from CallExpr call
where
  call.getCalleeName() = "eval" and
  not call.getArgument(0) instanceof ConstantString
select call, "Avoid calling eval with a non-constant argument."
