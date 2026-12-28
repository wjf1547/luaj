/*******************************************************************************
* Copyright (c) 2009 Luaj.org. All rights reserved.
*
* Permission is hereby granted, free of charge, to any person obtaining a copy
* of this software and associated documentation files (the "Software"), to deal
* in the Software without restriction, including without limitation the rights
* to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
* copies of the Software, and to permit persons to whom the Software is
* furnished to do so, subject to the following conditions:
*
* The above copyright notice and this permission notice shall be included in
* all copies or substantial portions of the Software.
* 
* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
* IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
* FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
* AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
* LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
* OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
* THE SOFTWARE.
******************************************************************************/
package org.luaj.vm2.lib.jse;

/**
 * Compatibility subclass of {@link org.luaj.vm2.lib.StringLib}.
 *
 * <p>Upstream 3.0.2 用本类覆盖 {@code format(String, double)}，转调
 * {@link java.lang.String#format} 来修浮点精度。那带来两个问题：依赖默认 Locale
 * （德语/法语环境小数点是逗号）、且只有 JsePlatform 生效（自定义 Globals 仍走坏实现）。
 * MiniShell fork 把格式化统一收进 core {@code StringLib.FormatDesc}，这里不再覆盖。
 */
public class JseStringLib extends org.luaj.vm2.lib.StringLib {
	
	/** public constructor */
	public JseStringLib() {
	}
}
